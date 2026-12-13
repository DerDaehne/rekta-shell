#!/bin/sh
# Installs the RPM on a clean Fedora system with Quickshell from its COPR and verifies it.
# Usage: ci-install-test.sh <directory holding the RPM>. Needs root.
set -eu
dir=${1:?usage: ci-install-test.sh <directory holding the RPM>}

# Stable updates only, like ci-build.sh.
dnf -y install dnf5-plugins
dnf -y copr enable errornointernet/quickshell

# The highest Qt minor (the 12 of Qt_6.12) among the requirements on stdin.
qt_minor() {
	sed -n 's/.*Qt_6\.\([0-9]*\)[_)].*/\1/p' | sort -n | tail -n 1
}

# Quickshell is built against one Qt and wants exactly it; rekta-shell may not want a newer one. Say so in one sentence
# instead of leaving it to the solver's report.
check_qt_minor() {
	rekta=$(rpm -qp --requires "$1" | qt_minor)
	quickshell=$(dnf repoquery --requires quickshell | qt_minor)
	[ -n "$quickshell" ] || { echo "the Quickshell COPR offers no Quickshell that names its Qt version." >&2; exit 1; }
	[ "${rekta:-0}" -le "$quickshell" ] && return 0
	echo "rekta-shell wants Qt 6.$rekta, but Quickshell from the COPR is built against Qt 6.$quickshell; build rekta-shell against the Qt that Quickshell uses (stable updates, not updates-testing)." >&2
	exit 1
}
check_qt_minor "$dir"/rekta-shell-[0-9]*.x86_64.rpm

# Every rekta-shell package of the build, whatever its name.
set --
for rpm in "$dir"/rekta-shell*.rpm; do
	case ${rpm##*/} in
	*.src.rpm | *-debuginfo-* | *-debugsource-*) ;;
	*) set -- "$@" "$rpm" ;;
	esac
done

# The build job may have seen a newer mirror state than this one: the RPM needs exactly the
# kwin-libs it was built against, which this container's mirror may not list yet. Retry on fresh metadata.
installed=false
for attempt in 1 2 3 4 5 6; do
	if dnf -y --refresh install "$@"; then
		installed=true
		break
	fi
	echo "install failed (attempt $attempt), waiting for the mirror" >&2
	sleep 60
done
$installed
rpm -V rekta-shell
rpm -q quickshell | grep -E '^quickshell-0\.3\.'
# The effects load only in the KWin they were built against.
rpm -q --requires rekta-shell | grep -Fx "kwin-libs(x86-64) = $(rpm -q --qf '%{version}' kwin-libs)"
# The package is the spec's version, snapshot included.
test "$(rpm -q --qf '%{version}' rekta-shell)" = "$(sh packaging/version.sh rpm)"
# The session's KWin defaults are the source tree's.
cmp kwin/kwinrc /usr/share/rekta-kwin/kwin/kwinrc
# The window switcher's layout is among the session's KWin parts and not where every session's KWin looks.
test -f /usr/share/rekta-kwin/kwin/tabbox/rekta-recent/contents/ui/main.qml
test ! -e /usr/share/kwin/tabbox/rekta-recent
# The splash is among the session's parts too, and Plasma's list of look-and-feel packages does not show it.
test -f /usr/share/rekta-kwin/splash/rekta-splash/contents/splash/Splash.qml
test ! -e /usr/share/plasma/look-and-feel/rekta-splash
# The shell reports the package's version, in the form of the tag.
test "$(rekta-shell --version)" = "rekta-shell $(sh packaging/version.sh tag)"
# The wallpapers are in KDE's format, with the license in the metadata.
rpm -V rekta-shell-backgrounds
test "$(rpm -q --qf '%{version}' rekta-shell-backgrounds)" = "$(sh packaging/version.sh rpm)"
rpm -q --qf '%{license}\n' rekta-shell-backgrounds | grep -Fx CC0-1.0
grep -F '"License": "CC0-1.0"' /usr/share/wallpapers/rekta-sky/metadata.json
test -f /usr/share/wallpapers/rekta-sky/contents/images/1920x1080.webp
# The directory's owner and the WebP reader come with the package: without either, Plasma's picker would not list it.
rpm -q --requires rekta-shell-backgrounds | grep -Fx kde-filesystem
rpm -q --requires rekta-shell-backgrounds | grep -Fx qt6-qtimageformats
test -e /usr/lib64/qt6/plugins/imageformats/libqwebp.so
# The shell brings both: its ground "sky" is offered in every install.
rpm -q --requires rekta-shell | grep -Fx "rekta-shell-backgrounds = $(rpm -q --qf '%{version}-%{release}' rekta-shell)"
# Figtree is one file in the system's font directory, under its licence, and fontconfig knows it.
rpm -V rekta-shell-fonts
test "$(rpm -q --qf '%{version}' rekta-shell-fonts)" = "$(sh packaging/version.sh rpm)"
rpm -q --qf '%{license}\n' rekta-shell-fonts | grep -Fx OFL-1.1
cmp 'fonts/figtree/Figtree[wght].ttf' '/usr/share/fonts/rekta-shell/Figtree[wght].ttf'
rpm -qL rekta-shell-fonts | grep -Fx /usr/share/licenses/rekta-shell-fonts/OFL.txt
fc-list : family file | grep -F '/usr/share/fonts/rekta-shell/' | grep -Fw Figtree
# The shell brings it: its text is set in it.
rpm -q --requires rekta-shell | grep -Fx "rekta-shell-fonts = $(rpm -q --qf '%{version}-%{release}' rekta-shell)"
# The update script is the package's and the release's one file, and runs on this system.
# rpmbuild rewrites only the shebang (/bin/sh to /usr/bin/sh), so everything after line 1 must match.
test -x /usr/bin/rekta-update
head -n 1 /usr/bin/rekta-update | grep -Ex '#!(/usr)?/bin/sh'
test "$(tail -n +2 packaging/fedora/rekta-update)" = "$(tail -n +2 /usr/bin/rekta-update)"
rekta-update --help | grep -F 'Usage: rekta-update'
