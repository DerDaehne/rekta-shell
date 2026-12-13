Name:           quickshell
Version:        0.3.2
# The Qt minor (6.12 is qt612) is part of the Release: a rebuild against a newer Qt is a newer package, which dnf installs
# over the old one (the same name, version and release would be skipped). "rekta" sorts above the same version built elsewhere
# and above Fedora's 0.2, and below the next Quickshell release.
%global qt_tag %(echo %{?_qt6_version} | cut -d. -f1,2 | tr -d .)
Release:        1.rekta.qt%{qt_tag}%{?dist}
Summary:        Flexible QtQuick based desktop shell toolkit

# Code is LGPL (LICENSE-GPL is the text it refers to); the Wayland protocol files are BSD-3-Clause (Hyprland),
# HPND-sell-variant and MIT (wlroots)
License:        LGPL-3.0-only AND BSD-3-Clause AND HPND-sell-variant AND MIT
URL:            https://quickshell.org/
Source0:        https://git.outfoxxed.me/quickshell/quickshell/archive/v%{version}.tar.gz#/%{name}-%{version}.tar.gz
# The download is checked against this before anything is built; the GitHub mirror's tarball has another sum
%global source_sha256 f14115a73c9fff6aa6399f924b632e88c3ce2cead2657f814a7825341f35baad

BuildRequires:  cmake
BuildRequires:  cmake(Qt6Core)
BuildRequires:  cmake(Qt6CorePrivate)
BuildRequires:  cmake(Qt6Qml)
BuildRequires:  cmake(Qt6QuickPrivate)
BuildRequires:  cmake(Qt6ShaderTools)
BuildRequires:  cmake(Qt6WaylandClient)
BuildRequires:  cmake(VulkanHeaders)
BuildRequires:  desktop-file-utils
BuildRequires:  gcc-c++
BuildRequires:  ninja-build
BuildRequires:  pkgconfig(CLI11)
BuildRequires:  pkgconfig(gbm)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(jemalloc)
BuildRequires:  pkgconfig(libdrm)
BuildRequires:  pkgconfig(libpipewire-0.3)
BuildRequires:  pkgconfig(pam)
BuildRequires:  pkgconfig(polkit-agent-1)
BuildRequires:  pkgconfig(wayland-client)
BuildRequires:  pkgconfig(wayland-protocols)
BuildRequires:  spirv-tools

# Quickshell uses Qt's private API, which RPM turns into Requires: libQt6*.so.6(Qt_6.N_PRIVATE_API): this build runs
# only on the Qt minor it was built against, and every rebuild against a newer Qt replaces it.
# Undetectable runtime dependencies:
Requires:       qt6-qtsvg%{?_isa}
Requires:       (qt6-qtwayland%{?_isa} if qt6-qtbase%{?_isa} < 6.10)

Provides:       desktop-notification-daemon = %{version}-%{release}
Provides:       PolicyKit-authentication-agent = %{version}-%{release}

%description
Quickshell is a toolkit for building status bars, widgets, lock screens, and
other desktop components using QtQuick. It can be used alongside a Wayland
compositor to build a complete desktop environment.

This build is made by the rekta-shell project, against the Qt of Fedora's
regular updates, because rekta-shell needs Quickshell 0.3.

%prep
echo '%{source_sha256}  %{SOURCE0}' | sha256sum --check -
%autosetup -C

%build
# cpptrace, which the crash handler needs, is not in Fedora.
# GIT_REVISION is the commit of the tag in Version (the tarball has no .git): change it with Version and source_sha256.
%cmake -GNinja \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DCMAKE_SKIP_INSTALL_RPATH=ON \
    -DDISTRIBUTOR="rekta-shell" \
    -DDISTRIBUTOR_DEBUGINFO_AVAILABLE=YES \
    -DINSTALL_QML_PREFIX=%{_lib}/qt6/qml \
    -DCRASH_HANDLER=OFF \
    -DGIT_REVISION=4f508be500dea6e5732cc3d50382a0048b17e7b1
%cmake_build

%install
%cmake_install

%check
desktop-file-validate %{buildroot}%{_datadir}/applications/*.desktop

%files
%license LICENSE LICENSE-GPL
%doc BUILD.md CONTRIBUTING.md README.md changelog/
%{_bindir}/qs
%{_bindir}/quickshell
%{_datadir}/applications/org.quickshell.desktop
%{_datadir}/icons/hicolor/scalable/apps/org.quickshell.svg
%{_qt6_qmldir}/Quickshell/

%changelog
* Sun Dec 13 2026 rekta-shell maintainers - 0.3.2-1.rekta.qt%{qt_tag}
- Quickshell 0.3.2, built by the rekta-shell project against Fedora's Qt
