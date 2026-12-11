#!/bin/sh
# Builds the RPM and SRPM of the checkout in the current directory inside a Fedora system and
# lints them. Usage: ci-build.sh <output directory>. Needs root and a git checkout.
set -eu
out=${1:?usage: ci-build.sh <output directory>}
spec=packaging/fedora/rekta-shell.spec
version=$(sh packaging/version.sh safe)

# Stable updates only: updates-testing carries the next Qt, which the Quickshell COPR is not built against.
dnf -y upgrade
dnf -y install rpm-build rpmlint dnf5-plugins git
dnf -y builddep "$spec"

git config --global --add safe.directory "$PWD"
top=$(mktemp -d)
mkdir -p "$top/SOURCES"
git archive --prefix="rekta-shell-$version/" -o "$top/SOURCES/rekta-shell-$version.tar.gz" HEAD
rpmbuild -ba --define "_topdir $top" "$spec"

mkdir -p "$out"
cp "$top"/RPMS/*/rekta-shell-[0-9]*.rpm "$top"/RPMS/*/rekta-shell-backgrounds-[0-9]*.rpm "$top"/RPMS/*/rekta-shell-fonts-[0-9]*.rpm "$top"/SRPMS/*.src.rpm "$out"
rpmlint --rpmlintrc packaging/fedora/rekta-shell.rpmlintrc "$out"/*.rpm
