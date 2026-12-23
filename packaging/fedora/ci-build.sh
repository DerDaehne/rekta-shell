#!/bin/sh
# Builds the RPMs and SRPMs of Quickshell and of the checkout in the current directory inside a Fedora system, one after
# the other against the same Qt, and lints them. Usage: ci-build.sh <output directory>. Needs root and a git checkout.
set -eu
out=${1:?usage: ci-build.sh <output directory>}
quickshell_spec=packaging/fedora/quickshell.spec
spec=packaging/fedora/rekta-shell.spec
version=$(sh packaging/version.sh safe)

# Stable updates only: updates-testing carries the next Qt, which Fedora's Quickshell and this build would not match.
dnf -y upgrade
dnf -y install rpm-build rpmlint dnf5-plugins git spectool
dnf -y builddep "$quickshell_spec" "$spec"

git config --global --add safe.directory "$PWD"
top=$(mktemp -d)
mkdir -p "$top/SOURCES"
spectool --get-files --directory "$top/SOURCES" "$quickshell_spec"
rpmbuild -ba --define "_topdir $top" "$quickshell_spec"
# The sources beside the checkout's own tarball: the tiling script and its licence.
for source in 1 2; do spectool --get-files --source "$source" --directory "$top/SOURCES" "$spec"; done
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
