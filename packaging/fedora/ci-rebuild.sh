#!/bin/sh
# Keeps the newest release installable when Fedora's stable updates bring another KWin or Qt: its RPMs run only on the
# ones their names carry. The release's files are the only state: their names, and the file "rebuild-unfinished" from the
# first change of a rebuild until its COPR build is done. CI only, not delivered.
# Usage: ci-rebuild.sh stale                    writes tag=<tag> to $GITHUB_OUTPUT when the newest release needs a rebuild
#        ci-rebuild.sh publish <tag> <dir>      puts the RPMs of <dir>, rebuilt from <tag>, into that release
#        ci-rebuild.sh finish <tag>             marks the rebuild of <tag> as done, after its COPR build
# Environment: GH_TOKEN and GH_REPO for gh; GITHUB_OUTPUT.
set -eu
here=$(dirname "$0")
unfinished=rebuild-unfinished

fail() {
	echo "::error::$*"
	exit 1
}

# The newest version of a package in the list "name version" in $offered.
offered_version() {
	printf '%s\n' "$offered" | sed -n "s/^$1 //p" | sort -V | tail -n 1
}

# Succeeds when an rekta-shell RPM of this Fedora in $names was not built for the KWin and Qt Fedora offers now.
is_stale() {
	built=$(printf '%s\n' "$names" | grep -E "^rekta-shell-.*\.fc$1\.(x86_64|noarch)\.rpm\$")
	newest=$(printf '%s\n' "$built" | sort -V | tail -n 1)
	case $newest in
	*.kwin*) ;;
	*)
		echo "::notice::Fedora $1: release $tag was made before releases named their KWin; the next release does"
		return 1
		;;
	esac
	built_kwin=${newest##*.kwin}
	built_kwin=${built_kwin%.fc*}
	offered=$(docker run --rm "registry.fedoraproject.org/fedora:$1" \
		dnf -q repoquery --available --latest-limit=1 --arch=x86_64 --qf '%{name} %{version}\n' kwin-libs qt6-qtbase) ||
		fail "could not ask Fedora $1 for its KWin and Qt"
	kwin=$(offered_version kwin-libs)
	qt=$(offered_version qt6-qtbase)
	[ -n "$kwin" ] && [ -n "$qt" ] || fail "Fedora $1 names no KWin or no Qt"
	if [ "${kwin%.*}" != "${built_kwin%.*}" ]; then
		echo "::warning::Fedora $1 has KWin $kwin, release $tag is written for KWin ${built_kwin%.*}: it needs a new spec, nothing is rebuilt"
		return 1
	fi
	mark=".qt$(echo "$qt" | cut -d. -f1,2 | tr -d .).kwin$kwin.fc$1."
	printf '%s\n' "$built" | grep -qvF "$mark" || return 1
	echo "Fedora $1 has KWin $kwin and Qt $qt, release $tag was not built for them"
}

stale() {
	tag=$(gh release list --exclude-drafts --limit 1 --json tagName --jq '.[].tagName')
	[ -n "$tag" ] || fail "no release found"
	names=$(gh release view "$tag" --json assets --jq '.assets[].name')
	if printf '%s\n' "$names" | grep -qx "$unfinished"; then
		echo "an earlier rebuild of release $tag did not finish"
		echo "tag=$tag" >>"$GITHUB_OUTPUT"
		return 0
	fi
	for fedora in $(printf '%s\n' "$names" | sed -n 's/^rekta-shell-[0-9].*\.fc\([0-9]*\)\.x86_64\.rpm$/\1/p' | sort -u); do
		if is_stale "$fedora"; then
			echo "tag=$tag" >>"$GITHUB_OUTPUT"
			return 0
		fi
	done
	echo "nothing to rebuild for release $tag"
}

# Files of one kind replace each other in a release: a package's binary RPM per Fedora, and its one SRPM.
kind_of() {
	case $1 in
	*.src.rpm) echo "${1%-*-*} src" ;;
	*) echo "${1%-*-*} .fc${1##*.fc}" ;;
	esac
}

# The released files of the same kind as the given name, in the current directory.
released_like() {
	for file in *.rpm; do
		[ "$(kind_of "$file")" != "$(kind_of "$1")" ] || echo "$file"
	done
}

# Takes one rebuilt file into the release's copy in the current directory, if it sorts after what is there: a mirror
# that lags behind gives an older build, which must not replace a newer one. Extends $upload and $remove.
take() {
	olds=$(released_like "${1##*/}")
	# shellcheck disable=SC2086 # file names without blanks
	newest=$(printf '%s\n' "${1##*/}" $olds | sort -V | tail -n 1)
	# only the built file can be missing here
	if [ ! -e "$newest" ]; then
		cp "$1" .
		upload="$upload $1"
	fi
	for old in $olds; do
		[ "$old" != "$newest" ] || continue
		rm "$old"
		remove="$remove $old"
	done
}

# GitHub can leave an empty asset in the state "starter" when an upload breaks off. It holds its name against a new upload.
remove_broken_uploads() {
	for broken in $(gh release view "$1" --json assets --jq '.assets[] | select(.state == "starter") | .name'); do
		gh release delete-asset "$1" "$broken" --yes
	done
}

# Every step leaves the release either consistent or refused by rekta-update's checksum check. The mark goes up before
# anything changes and old files go last, so a run that died anywhere is finished by the next one.
publish() {
	tag=$1
	built=$(cd "$2" && pwd)
	work=$(mktemp -d)
	trap 'rm -rf "$work"' EXIT
	remove_broken_uploads "$tag"
	gh release download "$tag" --dir "$work"
	# files an earlier run put there but did not list yet are left out of this check
	[ ! -e "$work/SHA256SUMS" ] || (cd "$work" && sha256sum --check --quiet --ignore-missing SHA256SUMS) ||
		fail "release $tag holds a file that does not match its SHA256SUMS"
	cp "$work/rekta-update" "$built/"
	listed=$(sh "$here/ci-release-assets.sh" "$built")
	upload=
	remove=
	cd "$work"
	for name in $(printf '%s\n' "$listed" | grep '\.rpm$'); do
		take "$built/$name"
	done
	if [ -z "$upload$remove" ] && [ ! -e "$unfinished" ]; then
		echo "::notice::the rebuild of $tag gave nothing the release does not have"
		return 0
	fi
	# never replaced once it is there: --clobber removes before it uploads
	if [ ! -e "$unfinished" ]; then
		echo "A rebuild of this release is under way or was broken off; the next daily run finishes it." >"$unfinished"
		gh release upload "$tag" "$unfinished"
	fi
	sha256sum -- *.rpm rekta-update >sums
	# shellcheck disable=SC2086 # file names without blanks
	[ -z "$upload" ] || gh release upload "$tag" $upload
	# --clobber leaves the release without the file for a moment, so an unchanged one stays
	if ! cmp -s sums SHA256SUMS; then
		mv sums SHA256SUMS
		gh release upload "$tag" SHA256SUMS --clobber
	fi
	for old in $remove; do
		gh release delete-asset "$tag" "$old" --yes
	done
	echo "published=true" >>"$GITHUB_OUTPUT"
}

case ${1:-} in
stale) stale ;;
publish) publish "${2:?tag}" "${3:?directory holding the RPMs}" ;;
finish) gh release delete-asset "${2:?tag}" "$unfinished" --yes ;;
*) fail "usage: ci-rebuild.sh stale | publish <tag> <directory holding the RPMs> | finish <tag>" ;;
esac
