Name:           rekta-shell
Version:        0.1.5^20261224.2034gitc75bc86
# A snapshot's Version is base^date.timegithash (Fedora's post-release snapshot); the git tag spells it base+date.time.hash
%global tag_version %(echo %{version} | tr '^' + | sed 's/git/./')
# The build directory and tarball keep to characters QUrl leaves alone: it encodes the "^" of a snapshot, so a path holding one no longer names the file
%global safe_version %(echo %{version} | sed 's/[^A-Za-z0-9._-]/./g')
# A release runs only on the KWin and the Qt minor it was built against, and names both: a rebuild of the same sources
# against newer ones is then a newer package for dnf, which otherwise would hold KWin back.
%global qt_tag %(echo %{?_qt6_version} | cut -d. -f1,2 | tr -d .)
Release:        1.qt%{qt_tag}%{?_kwin_version:.kwin%{_kwin_version}}%{?dist}
Summary:        Desktop shell for KDE Plasma 6 that follows Rekta Design

License:        MIT AND CC-BY-4.0
URL:            https://github.com/DerDaehne/rekta-shell
Source0:        https://github.com/DerDaehne/rekta-shell/archive/v%{tag_version}/rekta-shell-%{safe_version}.tar.gz
# The KWin script of the sub-package tiling-krohnkite, as its project releases it, and its licence, which the release leaves out
%global krohnkite_version 0.9.11.1
Source1:        https://codeberg.org/anametologin/Krohnkite/releases/download/%{krohnkite_version}/krohnkite-%{krohnkite_version}.kwinscript
Source2:        https://codeberg.org/anametologin/Krohnkite/raw/tag/%{krohnkite_version}/LICENSE#/krohnkite-LICENSE
# Change both with krohnkite_version
%global krohnkite_sha256 161930160cd071f79f2825af647092fcddfe1845dea85e66588e2a5946fa64f3
%global krohnkite_license_sha256 78db30bbf93af90846d93f470bb7c754be5307477c2c99270bb76ac4b14aa609

ExclusiveArch:  x86_64

BuildRequires:  cmake
BuildRequires:  gcc
BuildRequires:  gcc-c++
BuildRequires:  extra-cmake-modules
BuildRequires:  systemd-rpm-macros
BuildRequires:  kf6-rpm-macros
BuildRequires:  cmake(Qt6DBus)
BuildRequires:  cmake(Qt6Qml)
# The pace module takes the place of Qt Quick's animation driver, which only its private API hands out
BuildRequires:  cmake(Qt6QuickPrivate)
BuildRequires:  cmake(Qt6Widgets)
BuildRequires:  cmake(KWin)
# The notices module asks KWindowSystem for activation tokens
BuildRequires:  cmake(KF6WindowSystem) >= 6.19
BuildRequires:  pkgconfig(epoxy)
BuildRequires:  pkgconfig(libdrm)
# The clipboard module: libwayland-client, wayland-scanner (in wayland-devel) and the protocol ext-data-control-v1, which
# wayland-protocols has from 1.41; the tests play the compositor with libwayland-server
BuildRequires:  wayland-devel
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  pkgconfig(wayland-server)
BuildRequires:  pkgconfig(wayland-protocols) >= 1.41
BuildRequires:  qt6-qtbase-private-devel
# Plasma's own units, which %%check compares the session's drop-ins with
BuildRequires:  kwin
BuildRequires:  kf6-kded
BuildRequires:  plasma-workspace
BuildRequires:  desktop-file-utils
# The KWin script of the sub-package tiling-krohnkite is a zip
BuildRequires:  unzip
# The QML tests
BuildRequires:  qt6-qtdeclarative-devel
BuildRequires:  dbus-daemon
BuildRequires:  dbus-tools
# The QML tests read the picture of the ground "sky", a WebP
BuildRequires:  qt6-qtimageformats

# Quickshell 0.3: the release brings its own build (quickshell.spec), as Fedora has only 0.2
Requires:       (quickshell >= 0.3 with quickshell < 0.4)
# KWin loads an effect only when it was built against KWin's exact version and skips rekta-fadeback,
# rekta-metahold and rekta-reflow otherwise; Fedora rebuilds its own KWin plugins with KWin, nothing rebuilds these. So dnf
# keeps KWin at this version until a rekta-shell built against the new one is installed.
%{?_kwin_version:Requires: kwin-libs%{?_isa} = %{_kwin_version}}
Requires:       kwin
Requires:       plasma-workspace >= 6.8
Requires:       kpipewire
# The programs the shell runs, by path: rpmlint rejects the library packages that carry them by name
Requires:       /usr/bin/kscreen-doctor
Requires:       /usr/bin/canberra-gtk-play
Requires:       /usr/bin/xdg-open
Requires:       kf6-kirigami
Requires:       kf6-qqc2-desktop-style
# Figtree, which Fedora does not package
Requires:       %{name}-fonts = %{version}-%{release}
Requires:       qt6-qtdeclarative
# The ground "sky" is offered in every install: its picture, and with it the WebP reader
Requires:       %{name}-backgrounds = %{version}-%{release}
# The session answers network secrets and Bluetooth pairing through these agents (kded modules);
# without them rekta runs, but a saved network cannot ask for a password and no pairing is answered.
# Plasma's desktop group installs both; next to GNOME, whose agents belong to its own shell, they are missing.
Recommends:     plasma-nm
Recommends:     bluedevil

%description
rekta-shell is a desktop shell for KDE Plasma 6 on Wayland, built with
Quickshell, that follows Rekta Design. It runs as the session "rekta" next to
the regular Plasma session: Plasma services without the Plasma shell, with
rekta-shell in its place. The window manager effects of the shell are loaded
only in that session.

%package backgrounds
Summary:        Background images for rekta-shell, in KDE's wallpaper format
License:        CC0-1.0
BuildArch:      noarch
# /usr/share/wallpapers belongs to kde-filesystem, as for Fedora's own wallpaper packages
Requires:       kde-filesystem
# Qt reads WebP only through this plugin; without it Plasma's picker skips the package
Requires:       qt6-qtimageformats

%description backgrounds
The background images of rekta-shell, generated with Claude and placed in the
public domain (CC0). They are in the format of KDE's wallpapers, so Plasma's
picker finds them too. rekta-shell takes its ground "sky" from here.

%package fonts
Summary:        Figtree, the typeface of Rekta Design, for rekta-shell
License:        OFL-1.1
BuildArch:      noarch

%description fonts
Figtree (SIL Open Font License 1.1) as a variable font, in the version
Rekta Design pins. Fedora has no package of it; rekta-shell, its lock screen
and the login splash set their text in it, so it belongs to the system's
fonts.

%package plymouth
Summary:        Boot splash themes of rekta-shell for Plymouth: rekta and rekta-light
License:        MIT
BuildArch:      noarch
# The themes run in Plymouth's script plugin, a package of its own
Requires:       plymouth-plugin-script
# Without a text renderer in the initrd, Plymouth's script plugin crashes plymouthd while it loads a theme
Requires:       plymouth-plugin-label

%description plymouth
The boot splash of rekta-shell for Plymouth, in two themes: rekta (dark) and
rekta-light. They show the logo of the firmware where the firmware put it,
the word rekta below it and a large line running between them. Installing the
package chooses no theme: pick one with
"plymouth-set-default-theme -R rekta", and go back with
"plymouth-set-default-theme -R <your old theme>".

%package tiling-krohnkite
Summary:        Tiling windows in the rekta session, with the KWin script Krohnkite
License:        MIT
BuildArch:      noarch
Requires:       %{name} = %{version}-%{release}
Requires:       hicolor-icon-theme
# Fedora has no package of the script; this one holds it
Provides:       bundled(krohnkite) = %{krohnkite_version}

%description tiling-krohnkite
Installing this package makes the rekta session tile its windows with the KWin
script Krohnkite; removing it goes back. The Plasma session finds the script
in its list of KWin scripts, switched off.

%prep
echo '%{krohnkite_sha256}  %{SOURCE1}' | sha256sum --check -
echo '%{krohnkite_license_sha256}  %{SOURCE2}' | sha256sum --check -
%autosetup -n rekta-shell-%{safe_version}
unzip -q %{SOURCE1} -d krohnkite
cp -p %{SOURCE2} krohnkite/LICENSE
# At every start the script would copy its icons into the home directory with Python; the package installs them instead.
rm krohnkite/contents/ui/iconinstaller.qml krohnkite/contents/code/*.py

%build
%cmake_kf6 -DREKTA_DEFAULTS_FILE=%{_sysconfdir}/rekta-shell/defaults.json
%cmake_build

%install
%cmake_install
install -d %{buildroot}%{_sysconfdir}/rekta-shell
printf '{ "background": "solid" }\n' > %{buildroot}%{_sysconfdir}/rekta-shell/defaults.json
install -Dpm755 packaging/fedora/rekta-update %{buildroot}%{_bindir}/rekta-update
install -d %{buildroot}%{_datadir}/wallpapers
cp -pr backgrounds/rekta-sky %{buildroot}%{_datadir}/wallpapers/
install -d %{buildroot}%{_datadir}/plymouth/themes
cp -pr plymouth/rekta plymouth/rekta-light %{buildroot}%{_datadir}/plymouth/themes/
install -Dpm644 'fonts/figtree/Figtree[wght].ttf' '%{buildroot}%{_datadir}/fonts/rekta-shell/Figtree[wght].ttf'
install -Dpm644 kwin/tiling/kwinrc %{buildroot}%{_datadir}/rekta-kwin/kwin-tiling/kwinrc
install -d %{buildroot}%{_datadir}/kwin/scripts/krohnkite
cp -pr krohnkite/metadata.json krohnkite/contents %{buildroot}%{_datadir}/kwin/scripts/krohnkite/
icons=%{buildroot}%{_datadir}/icons/hicolor/scalable
install -Dpm644 krohnkite/contents/ui/appicon/krohnkite.svg $icons/apps/krohnkite.svg
for icon in krohnkite/contents/ui/layouts/*.svg; do
    install -Dpm644 "$icon" "$icons/actions/krohnkite-layout-${icon##*/}"
done

%check
# The session's KWin command is Plasma's, behind the wrapper that adds the rekta paths.
plasma=$(sed -n 's/^ExecStart=//p' %{_userunitdir}/plasma-kwin_wayland.service)
rekta=$(sed -n 's|^ExecStart=%{_libexecdir}/rekta-kwin ||p' \
    %{buildroot}%{_userunitdir}/plasma-kwin_wayland.service.d/rekta-session.conf)
test -n "$plasma"
if [ "$rekta" != "$plasma" ]; then
    echo "the rekta drop-in runs '$rekta' through rekta-kwin, plasma-kwin_wayland.service runs '$plasma'" >&2
    exit 1
fi
# The same for kded6.
plasma=$(sed -n 's/^ExecStart=//p' %{_userunitdir}/plasma-kded6.service)
rekta=$(sed -n 's|^ExecStart=%{_libexecdir}/rekta-kded ||p' \
    %{buildroot}%{_userunitdir}/plasma-kded6.service.d/rekta-session.conf)
test -n "$plasma"
if [ "$rekta" != "$plasma" ]; then
    echo "the rekta drop-in runs '$rekta' through rekta-kded, plasma-kded6.service runs '$plasma'" >&2
    exit 1
fi
# The same for KSplash.
plasma=$(sed -n 's/^ExecStart=//p' %{_userunitdir}/plasma-ksplash.service)
rekta=$(sed -n 's|^ExecStart=%{_libexecdir}/rekta-ksplash ||p' \
    %{buildroot}%{_userunitdir}/plasma-ksplash.service.d/rekta-session.conf)
test -n "$plasma"
if [ "$rekta" != "$plasma" ]; then
    echo "the rekta drop-in runs '$rekta' through rekta-ksplash, plasma-ksplash.service runs '$plasma'" >&2
    exit 1
fi

# The themes name the directory they are installed in, and the logo's path goes up through it to the root of the file system.
for theme in rekta rekta-light; do
    descriptor=%{buildroot}%{_datadir}/plymouth/themes/$theme/$theme.plymouth
    test "$(sed -n 's/^ImageDir=//p' $descriptor)" = %{_datadir}/plymouth/themes/$theme
    test "$(sed -n 's/^ScriptFile=//p' $descriptor)" = %{_datadir}/plymouth/themes/$theme/$theme.script
    test -f %{buildroot}%{_datadir}/plymouth/themes/$theme/$theme.script
    levels=$(sed -n 's/^ImageDir=//p' $descriptor | tr -cd / | wc -c)
    up=$(sed -n 's/^logo_file=//p' $descriptor | grep -o '\.\./' | wc -l)
    test "$levels" -le "$up"
done

# Plasma reads these in every session: the packages may put nothing there but the tiling script, which only the rekta
# session's own kwinrc switches on.
test "$(ls %{buildroot}%{_datadir}/kwin)" = scripts
test "$(ls %{buildroot}%{_datadir}/kwin/scripts)" = krohnkite
for path in %{_qt6_plugindir}/kwin %{_sysconfdir}/xdg; do
    if [ -e %{buildroot}$path ]; then
        echo "the package puts $path into every session" >&2
        exit 1
    fi
done

# The validator does not know DesktopNames, a key of session entries.
session_errors=$(desktop-file-validate %{buildroot}%{_datadir}/wayland-sessions/rekta.desktop 2>&1 | grep -v 'key "DesktopNames"' || true)
if [ -n "$session_errors" ]; then
    echo "$session_errors" >&2
    exit 1
fi
desktop-file-validate %{buildroot}%{_datadir}/applications/rekta-settings.desktop

# The tests of the flake check, against this system's Qt.
src=$PWD
mkdir -p qml-tests/home
cmake -S tests/counterpart -B qml-tests/counterpart -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=$src/qml-tests/counterpart-root -DCMAKE_INSTALL_LIBDIR=lib
cmake --build qml-tests/counterpart
cmake --install qml-tests/counterpart
cd qml-tests
export HOME=$PWD/home LANG=C.UTF-8 QT_QUICK_BACKEND=software
# Only the typeface, as the flake check has it: the system's other fonts and rules change the text metrics the tests measure.
cat > fonts.conf <<FONTS
<?xml version="1.0"?>
<fontconfig><dir>$src/fonts/figtree</dir><cachedir>$PWD/fontcache</cachedir></fontconfig>
FONTS
export FONTCONFIG_FILE=$PWD/fonts.conf
export QML_IMPORT_PATH=%{buildroot}%{_qt6_qmldir}:$src/qml-tests/counterpart-root/lib/qt-6/qml
# The picture of the ground "sky", where the package puts it
export XDG_DATA_DIRS=%{buildroot}%{_datadir}
QMLTESTRUNNER=%{_qt6_bindir}/qmltestrunner $src/tests/run-qml-tests.sh $src

%files
%license LICENSE LICENSE-docs NOTICE
%doc README.md
%{_bindir}/rekta-shell
%{_bindir}/rekta-settings
%{_bindir}/rekta-update
%{_libexecdir}/rekta-session
%{_libexecdir}/rekta-kwin
%{_libexecdir}/rekta-kded
%{_libexecdir}/rekta-ksplash
%{_datadir}/rekta-shell/
%{_datadir}/rekta-settings/
%{_datadir}/rekta-kwin/
%exclude %{_datadir}/rekta-kwin/kwin-tiling
%{_datadir}/rekta-kded/
%{_datadir}/rekta-session/
%{_datadir}/sounds/rekta/
%{_libdir}/rekta-kwin/
%{_qt6_qmldir}/RektaShell/
%{_datadir}/wayland-sessions/rekta.desktop
%{_datadir}/applications/rekta-settings.desktop
%{_userunitdir}/rekta-shell.service
%dir %{_userunitdir}/plasma-kwin_wayland.service.d
%{_userunitdir}/plasma-kwin_wayland.service.d/rekta-session.conf
%dir %{_userunitdir}/plasma-kded6.service.d
%{_userunitdir}/plasma-kded6.service.d/rekta-session.conf
%dir %{_userunitdir}/plasma-ksplash.service.d
%{_userunitdir}/plasma-ksplash.service.d/rekta-session.conf
%dir %{_userunitdir}/plasma-plasmashell.service.d
%{_userunitdir}/plasma-plasmashell.service.d/rekta-session.conf
%dir %{_userunitdir}/plasma-workspace.target.d
%{_userunitdir}/plasma-workspace.target.d/rekta-shell.conf
%dir %{_sysconfdir}/rekta-shell
%config(noreplace) %{_sysconfdir}/rekta-shell/defaults.json

%files backgrounds
%license backgrounds/LICENSE
%{_datadir}/wallpapers/rekta-sky/

%files tiling-krohnkite
%license krohnkite/LICENSE
%{_datadir}/rekta-kwin/kwin-tiling/
%{_datadir}/kwin/scripts/krohnkite/
%{_datadir}/icons/hicolor/scalable/apps/krohnkite.svg
%{_datadir}/icons/hicolor/scalable/actions/krohnkite-layout-*.svg

%files plymouth
%license LICENSE
%{_datadir}/plymouth/themes/rekta/
%{_datadir}/plymouth/themes/rekta-light/

%files fonts
%license fonts/figtree/OFL.txt
%{_datadir}/fonts/rekta-shell/

%changelog
* Thu Dec 24 2026 rekta-shell maintainers - 0.1.5^20261224.2034gitc75bc86-1
- Release 0.1.5+20261224.2034.c75bc86
* Thu Dec 24 2026 rekta-shell maintainers - 0.1.5^20261224.1726git1352175-1
- Release 0.1.5+20261224.1726.1352175
* Thu Dec 24 2026 rekta-shell maintainers - 0.1.5^20261224.1034git307e07b-1
- Release 0.1.5+20261224.1034.307e07b
* Tue Dec 22 2026 rekta-shell maintainers - 0.1.5^20261222.1433git082e33a-1
- Release 0.1.5+20261222.1433.082e33a
* Sun Dec 20 2026 rekta-shell maintainers - 0.1.5^20261220.2144gitf1b1718-1
- Release 0.1.5+20261220.2144.f1b1718
* Sat Dec 19 2026 rekta-shell maintainers - 0.1.5^20261219.2043git16b2a60-1
- Release 0.1.5+20261219.2043.16b2a60
* Fri Dec 11 2026 rekta-shell maintainers - 0.1.5^20261211.2136gitca599f8-1
- Release 0.1.5+20261211.2136.ca599f8
* Fri Dec 11 2026 rekta-shell maintainers - 0.1.5^20261211.2054git30e4beb-1
- Release 0.1.5+20261211.2054.30e4beb
* Thu Dec 10 2026 rekta-shell maintainers - 0.1.5^20261210.2046git608ad02-1
- Release 0.1.5+20261210.2046.608ad02
* Thu Dec 10 2026 rekta-shell maintainers - 0.1.5^20261210.1529gitaace56e-1
- Release 0.1.5+20261210.1529.aace56e
* Tue Dec 08 2026 rekta-shell maintainers - 0.1.5^20261208.2153gita05163b-1
- Release 0.1.5+20261208.2153.a05163b
* Mon Dec 07 2026 rekta-shell maintainers - 0.1.5^20261207.2145git3e6c7b3-1
- Release 0.1.5+20261207.2145.3e6c7b3
* Mon Dec 07 2026 rekta-shell maintainers - 0.1.5^20261207.2030gitbd1a424-1
- Release 0.1.5+20261207.2030.bd1a424
* Sun Dec 06 2026 rekta-shell maintainers - 0.1.5^20261206.1932gitb40ec32-1
- Release 0.1.5+20261206.1932.b40ec32
* Thu Dec 03 2026 rekta-shell maintainers - 0.1.5^20261203.2124git49acfb3-1
- Release 0.1.5+20261203.2124.49acfb3
* Thu Dec 03 2026 rekta-shell maintainers - 0.1.5^20261203.1742git707e101-1
- Release 0.1.5+20261203.1742.707e101
* Wed Dec 02 2026 rekta-shell maintainers - 0.1.5^20261202.2019gitd9c6350-1
- Release 0.1.5+20261202.2019.d9c6350
* Tue Dec 01 2026 rekta-shell maintainers - 0.1.5^20261201.2110git2726d4b-1
- Release 0.1.5+20261201.2110.2726d4b
* Mon Nov 30 2026 rekta-shell maintainers - 0.1.5^20261130.2136git1e4c4a6-1
- Release 0.1.5+20261130.2136.1e4c4a6
* Mon Nov 30 2026 rekta-shell maintainers - 0.1.5^20261130.1929git62a8ac3-1
- Release 0.1.5+20261130.1929.62a8ac3
* Sun Nov 29 2026 rekta-shell maintainers - 0.1.5^20261129.1810git9111081-1
- Release 0.1.5+20261129.1810.9111081
* Sun Nov 29 2026 rekta-shell maintainers - 0.1.5^20261129.1540git002a76c-1
- Release 0.1.5+20261129.1540.002a76c
* Thu Nov 26 2026 rekta-shell maintainers - 0.1.5^20261126.1838git4aa319b-1
- Release 0.1.5+20261126.1838.4aa319b
* Wed Nov 25 2026 rekta-shell maintainers - 0.1.5^20261125.2135git8a3458a-1
- Release 0.1.5+20261125.2135.8a3458a
* Tue Nov 24 2026 rekta-shell maintainers - 0.1.5^20261124.2041git23f7060-1
- Release 0.1.5+20261124.2041.23f7060
* Mon Nov 23 2026 rekta-shell maintainers - 0.1.5^20261123.1951git1b45490-1
- Release 0.1.5+20261123.1951.1b45490
* Sun Nov 22 2026 rekta-shell maintainers - 0.1.5^20261122.1913gitacb7e3b-1
- Release 0.1.5+20261122.1913.acb7e3b
* Sun Nov 22 2026 rekta-shell maintainers - 0.1.5^20261122.1844git70775ee-1
- Release 0.1.5+20261122.1844.70775ee
* Sat Nov 21 2026 rekta-shell maintainers - 0.1.5-1
- Release 0.1.5
* Sat Nov 21 2026 rekta-shell maintainers - 0.1.4-1
- Release 0.1.4
* Sat Nov 21 2026 rekta-shell maintainers - 0.1.3-1
- Release 0.1.3
* Fri Nov 20 2026 rekta-shell maintainers - 0.1.2-1
- Release 0.1.2
* Thu Nov 19 2026 rekta-shell maintainers - 0.1.1-1
- Release 0.1.1
* Thu Oct 29 2026 rekta-shell maintainers - 0.1.0-1
- First package
