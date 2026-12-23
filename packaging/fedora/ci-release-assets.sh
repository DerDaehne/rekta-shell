#!/bin/sh
# Writes SHA256SUMS over the release's files in a directory (every binary RPM, the SRPM of each package from the newest
# Fedora release, and rekta-update) and checks it. Prints the files to upload, SHA256SUMS last.
# Usage: ci-release-assets.sh <directory>
set -eu
cd "${1:?usage: ci-release-assets.sh <directory>}"
set --
for rpm in *.rpm; do
	case $rpm in
	*.src.rpm) ;;
	*) set -- "$@" "$rpm" ;;
	esac
done
# The newest Fedora release, by its number: the releases before it differ in their Qt and KWin.
for package in quickshell rekta-shell; do
	srpm=$(printf '%s\n' "$package"-[0-9]*.src.rpm | sed 's/.*\.fc\([0-9]*\)\.src\.rpm$/\1 &/' | sort -n | tail -n 1 | cut -d' ' -f2-)
	set -- "$@" "$srpm"
done
sha256sum "$@" rekta-update >SHA256SUMS
sha256sum --check SHA256SUMS >&2
printf '%s\n' "$@" rekta-update SHA256SUMS
