#!/bin/sh
# Installs the RPMs of the build on a clean Fedora system, over Fedora's own Quickshell, and verifies them.
# Usage: ci-install-test.sh <directory holding the RPMs>. Needs root.
set -eu
dir=${1:?usage: ci-install-test.sh <directory holding the RPMs>}

# Every binary package of the build, Quickshell and rekta-shell with its sub-packages, whatever their names.
set --
for rpm in "$dir"/quickshell-[0-9]*.rpm "$dir"/rekta-shell*.rpm; do
	case ${rpm##*/} in
	*.src.rpm | *-debuginfo-* | *-debugsource-*) ;;
	*) set -- "$@" "$rpm" ;;
	esac
done

# Fedora's own Quickshell is 0.2 and must give way to ours. Stable updates only, never updates-testing.
dnf -y install quickshell
fedora_quickshell=$(rpm -q --qf '%{version}\n' quickshell)
case $fedora_quickshell in
0.2.*) ;;
*)
	echo "Fedora now ships quickshell $fedora_quickshell (0.3 or newer), so there is nothing to replace; the replace-0.2 step of this test no longer applies and must be adapted." >&2
	exit 1
	;;
esac

# The boot splash themes only install: the system's theme is the same after them as before. plymouth-scripts brings
# plymouth-set-default-theme; it is installed first so that the answer before the install is on record.
dnf -y install plymouth-scripts
theme_before=$(plymouth-set-default-theme)

# The build job may have seen a newer mirror state than this one: the RPMs need exactly the Qt and the
# kwin-libs they were built against, which this container's mirror may not list yet. Retry on fresh metadata.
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
# Quickshell is ours, replaced Fedora's, runs, and was built against exactly the Qt this system has, which its release names.
qt_minor=$(rpm -q --qf '%{version}' qt6-qtbase | cut -d. -f2)
rpm -q --qf '%{version}-%{release}\n' quickshell | grep -E "^0\.3\.2-1\.rekta\.qt6${qt_minor}\.fc[0-9]+\$"
quickshell --version | grep -F 'Quickshell 0.3.2'
rpm -q --requires quickshell | grep -F "Qt_6.${qt_minor}_PRIVATE_API"
if rpm -q --requires quickshell | grep -E 'Qt_6\.[0-9]+_PRIVATE_API' | grep -vF "Qt_6.${qt_minor}_PRIVATE_API"; then exit 1; fi
# No third-party repository is in play.
if dnf -q repolist --all | grep -i copr; then exit 1; fi
# The release names the Qt and the KWin it was built for, which tells a rebuild from the build it replaces.
kwin=$(rpm -q --qf '%{version}' kwin-libs)
rpm -q --qf '%{release}\n' rekta-shell | grep -E "^1\.qt6${qt_minor}\.kwin$(echo "$kwin" | sed 's/\./\\./g')\.fc[0-9]+\$"
# The shell was built against this Qt too: its module RektaShell.Pace reaches into Qt Quick's render loop.
rpm -q --requires rekta-shell | grep -F "Qt_6.${qt_minor}_PRIVATE_API"
if rpm -q --requires rekta-shell | grep -E 'Qt_6\.[0-9]+_PRIVATE_API' | grep -vF "Qt_6.${qt_minor}_PRIVATE_API"; then exit 1; fi
# The effects load only in the KWin they were built against.
rpm -q --requires rekta-shell | grep -Fx "kwin-libs(x86-64) = $(rpm -q --qf '%{version}' kwin-libs)"
# The package is the spec's version, snapshot included.
test "$(rpm -q --qf '%{version}' rekta-shell)" = "$(sh packaging/version.sh rpm)"
# The session's KWin defaults are the source tree's.
cmp kwin/kwinrc /usr/share/rekta-kwin/kwin/kwinrc
# Each effect the session's kwinrc turns on as a plugin is there and finds its libraries.
for effect in rekta-fadeback rekta-metahold rekta-reflow; do
	grep -qx "${effect}Enabled=true" /usr/share/rekta-kwin/kwin/kwinrc
	plugin=/usr/lib64/rekta-kwin/plugins/kwin/effects/plugins/$effect.so
	test -f "$plugin"
	if ldd "$plugin" | grep "not found"; then exit 1; fi
done
# The window switcher's layout is among the session's KWin parts and not where every session's KWin looks.
test -f /usr/share/rekta-kwin/kwin/tabbox/rekta-recent/contents/ui/main.qml
test ! -e /usr/share/kwin/tabbox/rekta-recent
# The shell and the settings app collect garbage in one go, which Qt needs until it has the fix.
grep -Fx "//@ pragma DefaultEnv QV4_GC_TIMELIMIT = 0" /usr/share/rekta-shell/shell.qml
grep -Fx "//@ pragma DefaultEnv QV4_GC_TIMELIMIT = 0" /usr/share/rekta-settings/shell.qml
# The splash is among the session's parts too, and Plasma's list of look-and-feel packages does not show it.
test -f /usr/share/rekta-kwin/splash/rekta-splash/contents/splash/Splash.qml
test ! -e /usr/share/plasma/look-and-feel/rekta-splash
# The clipboard module is installed and finds its libraries.
clipboard=$(rpm -ql rekta-shell | grep /RektaShell/Clipboard/librektashellclipboard.so)
test -n "$clipboard"
ldd "$clipboard" | grep -F libwayland-client.so
if ldd "$clipboard" | grep -F "not found"; then exit 1; fi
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
# The boot splash: installed as data, no theme chosen, both themes offered, and the admin's choice then takes hold.
rpm -V rekta-shell-plymouth
test "$(rpm -q --qf '%{version}' rekta-shell-plymouth)" = "$(sh packaging/version.sh rpm)"
test "$(rpm -q --qf '%{arch}' rekta-shell-plymouth)" = noarch
rpm -q --qf '%{license}\n' rekta-shell-plymouth | grep -Fx MIT
test -z "$(rpm -q --scripts --triggers rekta-shell-plymouth)"
# The script plugin needs the label plugin in the initrd, or plymouthd crashes while it loads a theme.
rpm -q --requires rekta-shell-plymouth | grep -Fx plymouth-plugin-label
rpm -q plymouth-plugin-label
test "$(plymouth-set-default-theme)" = "$theme_before"
plymouth-set-default-theme --list | grep -Fx rekta
plymouth-set-default-theme --list | grep -Fx rekta-light
diff -r plymouth/rekta /usr/share/plymouth/themes/rekta
diff -r plymouth/rekta-light /usr/share/plymouth/themes/rekta-light
plymouth-set-default-theme rekta
test "$(plymouth-set-default-theme)" = rekta
# Tiling: the script and its licence come with the package, unchanged but for the icon installer, and KWin's command gets the
# switch only in the rekta session and only while the package is installed. The person's own choice comes last, installed or not.
rpm -V rekta-shell-tiling-krohnkite
test "$(rpm -q --qf '%{arch}' rekta-shell-tiling-krohnkite)" = noarch
rpm -q --qf '%{license}\n' rekta-shell-tiling-krohnkite | grep -Fx MIT
rpm -qL rekta-shell-tiling-krohnkite | grep -Fx /usr/share/licenses/rekta-shell-tiling-krohnkite/LICENSE
grep -F 'MIT License' /usr/share/licenses/rekta-shell-tiling-krohnkite/LICENSE
rpm -q --requires rekta-shell-tiling-krohnkite | grep -Fx "rekta-shell = $(rpm -q --qf '%{version}-%{release}' rekta-shell)"
grep -F '"Id": "krohnkite"' /usr/share/kwin/scripts/krohnkite/metadata.json
test -f /usr/share/kwin/scripts/krohnkite/contents/code/script.js
test ! -e /usr/share/kwin/scripts/krohnkite/contents/ui/iconinstaller.qml
if rpm -q --requires rekta-shell-tiling-krohnkite | grep -i python; then exit 1; fi
if rpm -q --requires rekta-shell | grep -F rekta-shell-tiling-krohnkite; then exit 1; fi
cmp kwin/tiling/kwinrc /usr/share/rekta-kwin/kwin-tiling/kwinrc
chosen=/nonexistent/.local/state/rekta-shell/kwin
kwin_config_dirs() { env -u XDG_CONFIG_DIRS -u XDG_STATE_HOME HOME=/nonexistent XDG_SESSION_DESKTOP="$1" /usr/libexec/rekta-kwin printenv XDG_CONFIG_DIRS || true; }
test "$(kwin_config_dirs rekta)" = "/usr/share/rekta-kwin/kwin:/usr/share/rekta-kwin/kwin-tiling:$chosen:/etc/xdg"
test -z "$(kwin_config_dirs KDE)"
rpm -e rekta-shell-tiling-krohnkite
test ! -e /usr/share/rekta-kwin/kwin-tiling
test ! -e /usr/share/kwin/scripts/krohnkite
test "$(kwin_config_dirs rekta)" = "/usr/share/rekta-kwin/kwin:$chosen:/etc/xdg"
# The update script is the package's and the release's one file, and runs on this system.
# rpmbuild rewrites only the shebang (/bin/sh to /usr/bin/sh), so everything after line 1 must match.
test -x /usr/bin/rekta-update
head -n 1 /usr/bin/rekta-update | grep -Ex '#!(/usr)?/bin/sh'
test "$(tail -n +2 packaging/fedora/rekta-update)" = "$(tail -n +2 /usr/bin/rekta-update)"
rekta-update --help | grep -F 'Usage: rekta-update'
