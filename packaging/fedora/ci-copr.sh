#!/bin/sh
# Builds the release's SRPMs in the project's COPR, Quickshell first: rekta-shell builds against it in the chroot.
# Without COPR_LOGIN and COPR_TOKEN (forks, a repository that has no account yet) it only says so and succeeds.
# Environment: COPR_LOGIN, COPR_TOKEN, COPR_USERNAME, COPR_TOKEN_EXPIRES (the token's last day, YYYY-MM-DD).
# Usage: ci-copr.sh build <directory holding the SRPMs> <chroot>...    CI only, not delivered.
set -eu
project=rekta-shell
copr_url=https://copr.fedorainfracloud.org

fail() {
	echo "::error::$*"
	exit 1
}

# Sets newest_srpm to the file of the newest Fedora release, by its number, as in ci-release-assets.sh.
find_srpm() {
	newest_srpm=$(printf '%s\n' "$1/$2"-[0-9]*.src.rpm | sed 's/.*\.fc\([0-9]*\)\.src\.rpm$/\1 &/' | sort -n | tail -n 1 | cut -d' ' -f2-)
	[ -e "$newest_srpm" ] || fail "no $2 SRPM in $1"
}

check_expiry() {
	case ${COPR_TOKEN_EXPIRES:-} in
	[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
	*) fail "COPR_TOKEN_EXPIRES must be the last day of the COPR token as YYYY-MM-DD; set the repository variable" ;;
	esac
	expires=$(date -u -d "$COPR_TOKEN_EXPIRES" +%s) || fail "COPR_TOKEN_EXPIRES is not a date: $COPR_TOKEN_EXPIRES"
	days_left=$((expires / 86400 - $(date -u +%s) / 86400))
	[ "$days_left" -ge 0 ] || fail "the COPR token ran out on $COPR_TOKEN_EXPIRES; create a new one at COPR's API page and update COPR_LOGIN, COPR_TOKEN and COPR_TOKEN_EXPIRES"
	[ "$days_left" -gt 30 ] || echo "::warning::the COPR token runs out in $days_left days, on $COPR_TOKEN_EXPIRES; create a new one at COPR's API page"
}

write_config() {
	umask 077
	mkdir -p "$HOME/.config"
	printf '[copr-cli]\nusername = %s\nlogin = %s\ntoken = %s\ncopr_url = %s\n' \
		"$COPR_USERNAME" "$COPR_LOGIN" "$COPR_TOKEN" "$copr_url" >"$HOME/.config/copr"
}

# Waits for the build and fails with it, so the next package never starts after a failed one.
build() {
	package_srpm=$1
	shift
	chroots=
	for chroot in "$@"; do
		chroots="$chroots --chroot $chroot"
	done
	# shellcheck disable=SC2086 # the chroots are separate words
	copr-cli build $chroots "$COPR_USERNAME/$project" "$package_srpm"
}

[ "${1:-}" = build ] && [ $# -ge 3 ] || fail "usage: ci-copr.sh build <directory holding the SRPMs> <chroot>..."
dir=$2
shift 2

if [ -z "${COPR_LOGIN:-}" ] || [ -z "${COPR_TOKEN:-}" ]; then
	echo "::notice::COPR build skipped: no credentials (COPR_LOGIN, COPR_TOKEN) in this repository"
	exit 0
fi
[ -n "${COPR_USERNAME:-}" ] || fail "COPR_USERNAME is not set; set the repository variable"
check_expiry
find_srpm "$dir" quickshell
quickshell=$newest_srpm
find_srpm "$dir" rekta-shell
rekta_shell=$newest_srpm

# copr-cli exits 0 when interrupted; without this a cancelled job would go on to build rekta-shell.
trap 'echo "::error::interrupted"; exit 130' INT TERM
dnf -y install copr-cli
write_config
build "$quickshell" "$@"
build "$rekta_shell" "$@"
