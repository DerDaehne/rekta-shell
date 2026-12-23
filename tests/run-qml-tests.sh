#!/bin/sh
# Runs the QML tests in the working directory, each file in a runner and on a bus of its own, at most six files at once.
# Given test file names, it runs only those, and of a name written tst_<name>.qml::<function> only that function. The caller sets QML_IMPORT_PATH, QT_PLUGIN_PATH, XDG_DATA_DIRS, FONTCONFIG_FILE,
# QT_QUICK_BACKEND, HOME and LANG, and puts dbus-run-session and dbus-send on PATH; no other variable reaches the tests but QML_XHR_ALLOW_FILE_READ, which only the splash's test gets, and the shell's QV4_GC_TIMELIMIT,
# so neither the desktop's bus, display nor QML modules can; they run offscreen and find no system bus. QMLTESTRUNNER names the runner
# (default: qmltestrunner on PATH), DBUS_SESSION_CONFIG the config each private bus is made from (default /usr/share/dbus-1/session.conf), TZDIR the zone files for the
# clock test, NIX_BUILD_CORES the cores to use (default and 0: all). CONTACT_SHEETS=1 also renders the contact sheets
# into the working directory; without it their tests skip.
set -eu
root=${1:?usage: run-qml-tests.sh <directory holding shell/ and tests/> [tst_<name>.qml[::<function>] ...]}
shift
# A file that has not ended after five minutes hangs: the slowest takes well under one.
export root runner="${QMLTESTRUNNER:-qmltestrunner}" logs="$(mktemp -d)" limit=300 sheets="${CONTACT_SHEETS:+contact-sheets}"
trap 'rm -rf "$logs"' EXIT

# The tests collect garbage as the shell does: the setting is read from the shell's own file, never written twice.
gc=$(sed -n "s|^//@ pragma DefaultEnv \\(QV4_GC_TIMELIMIT\\) = |\\1=|p" "$root/shell/shell.qml")
export gc

# The bus of each file can start org.example.Prober, as it would an app with a .service file: the program calls
# Activated at the counterpart, which tells a test that a call to that name started it.
mkdir "$logs/services"
cat > "$logs/services/org.example.Prober.service" <<SERVICE
[D-BUS Service]
Name=org.example.Prober
Exec=$(command -v sh) -c "exec $(command -v dbus-send) --session --print-reply --dest=org.rekta.Counterpart /echo org.rekta.Echo.Activated >/dev/null"
SERVICE
# Only the test's own service directory: the system's would start a real daemon the tests stand in for (ksystemstats on Fedora).
sed -e '/<servicedir>/d' -e '/<include/d' -e "s|<standard_session_servicedirs */>|<servicedir>$logs/services</servicedir>|" "${DBUS_SESSION_CONFIG:-/usr/share/dbus-1/session.conf}" > "$logs/session.conf"
export conf="$logs/session.conf"
cores=${NIX_BUILD_CORES:-0}
[ "$cores" -gt 0 ] || cores=$(nproc)
[ "$cores" -le 6 ] || cores=6

# The import path without the directory that holds RektaShell.DBus.
without_rekta_dbus() {
	printf '%s\n' "${QML_IMPORT_PATH:-}" | tr : '\n' | while read -r dir; do
		[ -e "$dir/RektaShell/DBus" ] || printf '%s\n' "$dir"
	done | paste -sd : -
}

# One job per line: a test file, then the name and environment of a second run of it. The second run follows the
# first, so the contact sheets it saves over the first one's are always its own.
list_jobs() {
	if [ $# -gt 0 ]; then
		for file; do echo "${file##*/}"; done
		return
	fi
	for file in "$root"/tests/tst_*.qml; do
		case ${file##*/} in
		# Week numbers count days across a daylight saving change, which a build zone of UTC has none of.
		tst_clock.qml) echo "tst_clock.qml berlin TZ=Europe/Berlin" ;;
		# A picture icon's own size counts in logical px on a scaled display too.
		tst_pictureicon.qml) echo "tst_pictureicon.qml scaled QT_SCALE_FACTOR=2" ;;
		# Without the shell's D-Bus module the lock screen shows no count of notifications and still unlocks.
		tst_lockscreen.qml) echo "tst_lockscreen.qml without-dbus QML_IMPORT_PATH=$(without_rekta_dbus)" ;;
		# Desktop entries read in German, for their translations.
		tst_appentries.qml) echo "tst_appentries.qml german LC_MESSAGES=de_DE.UTF-8@euro" ;;
		*) echo "${file##*/}" ;;
		esac
	done
}

# The result of a run is read from a file only the runner writes: the bus daemon's stderr shares the log and may leave a half line before Totals.
# A bus of its own for each file, which exists only while it runs. The stand-ins take the place of the modules from
# Quickshell and Plasma that a service imports. Each run prints its result as it ends.
list_jobs "$@" | xargs -L 1 -P "$cores" sh -c '
	run() {
		name=$1 file=${2%%::*}
		only=
		# The runner knows a function as <test case>::<function>.
		[ "$file" = "$2" ] || only="$(sed -n "s/^    name: \"\(.*\)\"$/\1/p" "$root/tests/$file")::${2#*::}"
		shift 2
		# Only the splash test reads files from QML, so no other test can hide a file read that fails in the shell.
		xhr=
		[ "$file" != tst_splash.qml ] || xhr=QML_XHR_ALLOW_FILE_READ=1
		status=0
		: > "$logs/$name.result"
		env -i PATH="$PATH" ${HOME+"HOME=$HOME"} ${LANG+"LANG=$LANG"} ${TMPDIR+"TMPDIR=$TMPDIR"} ${TZDIR+"TZDIR=$TZDIR"} ${xhr:+"$xhr"} ${gc:+"$gc"} \
			${QML_IMPORT_PATH+"QML_IMPORT_PATH=$QML_IMPORT_PATH"} ${QT_PLUGIN_PATH+"QT_PLUGIN_PATH=$QT_PLUGIN_PATH"} ${XDG_DATA_DIRS+"XDG_DATA_DIRS=$XDG_DATA_DIRS"} \
			${FONTCONFIG_FILE+"FONTCONFIG_FILE=$FONTCONFIG_FILE"} ${QT_QUICK_BACKEND+"QT_QUICK_BACKEND=$QT_QUICK_BACKEND"} \
			QT_QPA_PLATFORM=offscreen DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent/system_bus_socket "$@" \
			dbus-run-session --config-file="$conf" -- timeout "$limit" \
			"$runner" ${sheets:+-file-selector "$sheets"} -import "$root/shell" -import "$root/tests/stand-ins" \
			-input "$root/tests/$file" ${only:+"$only"} \
			-o "$logs/$name.result,txt" -o -,txt > "$logs/$name.log" 2>&1 || status=$?
		[ "$status" -ne 124 ] || echo "timed out after $limit s" >> "$logs/$name.log"
		[ "$status" -eq 0 ] || : > "$logs/$name.failed"
		echo "$name: $(grep "^Totals:" "$logs/$name.result" || tail -n 1 "$logs/$name.log")"
	}
	run "${1%.qml}" "$1"
	[ $# -lt 3 ] || run "${1%.qml}-$2" "$1" "$3"
' sh

failures=""
for log in "$logs"/*.log; do
	name=$(basename "$log" .log)
	if [ -e "$logs/$name.failed" ] || ! grep -q "^Totals:" "$logs/$name.result"; then
		failures="$failures $name"
		echo "=== $name failed:"
		cat "$log"
	fi
done
awk '/^Totals:/ { passed += $2; failed += $4; skipped += $6; blacklisted += $8 }
	END { printf "Totals: %d passed, %d failed, %d skipped, %d blacklisted\n", passed, failed, skipped, blacklisted }' "$logs"/*.result
[ -n "$failures" ] || exit 0
for name in $failures; do
	{ grep -e "^FAIL!" "$logs/$name.result" || grep -e "^timed out" "$logs/$name.log" || echo "ended without a result"; } | sed "s/^/$name: /"
done
exit 1
