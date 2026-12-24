#!/bin/sh
# Builds the RPMs and SRPMs of Quickshell and of the checkout in the current directory inside a Fedora system, one after
# the other against the same Qt, and lints them. Needs root and a git checkout.
# Usage: ci-build.sh <output directory> [<Quickshell cache directory>]
#        ci-build.sh --cache-key    prepares the system and prints "key=<Quickshell cache key>"
# With a cache directory, Quickshell's RPMs come from it when they fit; otherwise they are built and put into it.
set -eu
out=${1:?usage: ci-build.sh <output directory> [<cache directory>] | --cache-key}
cache=${2-}
quickshell_spec=packaging/fedora/quickshell.spec
spec=packaging/fedora/rekta-shell.spec
version=$(sh packaging/version.sh safe)

# Stable updates only: updates-testing carries the next Qt, which Fedora's Quickshell and this build would not match.
prepare() {
	dnf -y upgrade
	dnf -y install rpm-build rpmlint dnf5-plugins git spectool
	dnf -y builddep "$quickshell_spec" "$spec"
}

if [ "$out" = --cache-key ]; then
	prepare >&2
	key=$(sh packaging/fedora/ci-quickshell-cache.sh key)
	echo "key=$key"
	exit
fi
prepare

git config --global --add safe.directory "$PWD"
top=$(mktemp -d)
mkdir -p "$top/SOURCES"

# Quickshell's binary RPMs that go into the output, and its SRPM.
quickshell_rpms() {
	for rpm in "$top"/RPMS/*/quickshell*.rpm "$top"/SRPMS/quickshell*.src.rpm; do
		case ${rpm##*/} in
		*-debuginfo-* | *-debugsource-*) ;;
		*) echo "$rpm" ;;
		esac
	done
}

if [ -n "$cache" ] && sh packaging/fedora/ci-quickshell-cache.sh restore "$cache" "$top/restored"; then
	echo "Quickshell comes from the cache" >&2
	mkdir -p "$top/RPMS/cached" "$top/SRPMS"
	mv "$top"/restored/*.src.rpm "$top/SRPMS"
	mv "$top"/restored/*.rpm "$top/RPMS/cached"
else
	spectool --get-files --directory "$top/SOURCES" "$quickshell_spec"
	rpmbuild -ba --define "_topdir $top" "$quickshell_spec"
	if [ -n "$cache" ]; then
		# The paths are rpmbuild's own, without blanks.
		# shellcheck disable=SC2046
		sh packaging/fedora/ci-quickshell-cache.sh save "$cache" $(quickshell_rpms)
	fi
fi

# The sources beside the checkout's own tarball: the tiling script and its licence.
rpmspec --parse "$spec" | sed -n 's/^Source[1-9]: *//p' | while read -r url; do
	curl --fail --silent --show-error --location --retry 2 --output "$top/SOURCES/${url##*/}" "${url%%#*}" || exit 1
done
git archive --prefix="rekta-shell-$version/" -o "$top/SOURCES/rekta-shell-$version.tar.gz" HEAD
rpmbuild -ba --define "_topdir $top" "$spec"

mkdir -p "$out"
for rpm in "$top"/RPMS/*/quickshell*.rpm "$top"/RPMS/*/rekta-shell*.rpm; do
	case ${rpm##*/} in
	*-debuginfo-* | *-debugsource-*) ;;
	*) cp "$rpm" "$out" ;;
	esac
done
cp "$top"/SRPMS/*.src.rpm "$out"
rpmlint --rpmlintrc packaging/fedora/rekta-shell.rpmlintrc "$out"/*.rpm
