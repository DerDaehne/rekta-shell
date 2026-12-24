#!/bin/sh
# The Quickshell RPMs kept from one CI run to the next. Run from the checkout's root in the prepared Fedora system.
# Usage: ci-quickshell-cache.sh key
#        ci-quickshell-cache.sh save <cache directory> <rpm>...
#        ci-quickshell-cache.sh restore <cache directory> <directory for the RPMs>
# restore exits 1 and copies nothing unless the cache holds exactly what save noted, for the same key.
set -eu
spec=packaging/fedora/quickshell.spec
note=SHA256SUMS

# The spec (it pins the tarball's sum), Fedora, the architecture and the exact Qt the build stands on.
key() {
	spec_sum=$(sha256sum "$spec")
	fedora=$(rpm -E %fedora)
	arch=$(uname -m)
	qt=$(rpm -q --qf '_%{VERSION}-%{RELEASE}' qt6-qtbase-devel qt6-qtdeclarative-devel)
	echo "quickshell-${spec_sum%% *}-fc$fedora-$arch-qt$qt"
}

save() {
	dir=$1
	shift
	rm -rf "$dir"
	mkdir -p "$dir"
	cp "$@" "$dir"
	current=$(key)
	echo "$current" >"$dir/key"
	(cd "$dir" && sha256sum -- *.rpm >"$note")
}

fits() {
	[ -f "$1/key" ] && [ -f "$1/$note" ] || return 1
	current=$(key)
	[ "$(cat "$1/key")" = "$current" ] || return 1
	(cd "$1" && sha256sum --check --strict --quiet "$note") >&2 || return 1
	version=$(sed -n 's/^Version: *//p' "$spec")
	for file in "$1"/*.rpm; do
		grep -qF "  ${file##*/}" "$1/$note" || return 1
		found=$(rpm -qp --qf '%{NAME} %{VERSION}' "$file") || return 1
		case $found in
		"quickshell $version" | quickshell-*" $version") ;;
		*) return 1 ;;
		esac
	done
}

case ${1-} in
key) key ;;
save)
	shift
	save "$@"
	;;
restore)
	fits "$2" || exit 1
	mkdir -p "$3"
	cp "$2"/*.rpm "$3"
	;;
*)
	echo "usage: ci-quickshell-cache.sh key | save <dir> <rpm>... | restore <dir> <to>" >&2
	exit 2
	;;
esac
