#!/bin/sh
# Runs rekta-update with stand-ins and compares every word it says: rekta-update.sh <the script> [<shell>] [<file for all outputs>]
# In the stand-in for curl, slow stops for FAKE_SECONDS, or until it is killed, after 2.1 MB. A stand-in that stops names itself in
# stuck.pid. No run may take longer than 40 seconds.
# Needs curl, jq and util-linux's script, which gives a run a terminal. rpm keeps its packages in state/, dnf changes them there.
set -eu
update=$(realpath "$1")
shell=${2:-sh}
record=${3:-/dev/null}
[ "$record" = /dev/null ] || { : >"$record"; record=$(realpath "$record"); }
world=$(mktemp -d)
trap 'rm -rf "$world"' EXIT
cd "$world"
mkdir bin release state tmp
real_curl=$(command -v curl)

old='0.1.5^20261222.1433git082e33a-1.qt612.kwin6.8.4.fc45'
new='0.1.5^20261224.1034git307e07b-1.qt612.kwin6.8.4.fc45'
file_version=$(printf %s "$new" | tr '^' .)
shell_rpm=rekta-shell-$file_version.x86_64.rpm
escape=$(printf '\033')

make_release() {
	head -c 1957824 /dev/zero >release/quickshell-0.3.2-1.rekta.qt612.fc45.x86_64.rpm
	head -c 809825 /dev/zero >"release/$shell_rpm"
	head -c 939714 /dev/zero >"release/rekta-shell-backgrounds-$file_version.noarch.rpm"
	head -c 45497 /dev/zero >"release/rekta-shell-fonts-$file_version.noarch.rpm"
	head -c 21397 /dev/zero >"release/rekta-shell-plymouth-$file_version.noarch.rpm"
	head -c 130913 /dev/zero >"release/rekta-shell-tiling-krohnkite-$file_version.noarch.rpm"
	(cd release && sha256sum -- * >SHA256SUMS)
}

english_notes='rekta-shell 0.1.5, session release of 2026-12-24

The Start rises in waves, everything moves at the pace of your screen, the
shell has its own sounds, Meta+V brings back what you copied, and your
windows can tile.
'
german_notes='
## Auf Deutsch

Der Start steigt in Wellen auf, alles bewegt sich im Takt deines Bildschirms,
rekta hat eigene Klänge, Meta+V holt Kopiertes zurück, und deine Fenster
können kacheln.
'
# The answer of GitHub's release list, with the notes given.
publish() {
	for f in release/*; do
		jq -n --arg name "${f##*/}" --arg url "file://$world/$f" --argjson size "$(wc -c <"$f")" \
			'{name: $name, size: $size, browser_download_url: $url}'
	done | jq -s --arg body "$1" '[{tag_name: "v0.1.5+20261224.1034.307e07b", assets: ., body: $body}]' >api.json
}

cat >bin/rpm <<'STUB'
#!/bin/sh
for last; do :; done
case "$*" in
"-E %fedora") echo 45 ;;
-qf*)
	case ${FAKE_OWNED:-}:$last in 1:bin/* | 1:"$WORLD"/bin/*) echo rekta-shell ;; *) echo "file $last is not owned by any package"; exit 1 ;; esac ;;
-qa*)
	for f in "$WORLD"/state/*; do
		case "$*" in *installtime*) when=" $(stat -c %y "$f")" ;; *) when= ;; esac
		echo "${f##*/}-$(cat "$f")$when"
	done ;;
--eval*)
	set -- $(echo "$2" | sed "s/.*vercmp('\([^']*\)', '\([^']*\)').*/\1 \2/")
	if [ "$1" = "$2" ]; then echo 0; elif [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]; then echo 1; else echo -1; fi ;;
-q*)
	[ -f "$WORLD/state/$last" ] || { echo "package $last is not installed"; exit 1; }
	grep . "$WORLD/state/$last" ;;
esac
STUB
cat >bin/dnf <<'STUB'
#!/bin/sh
echo "$*" >>"$WORLD/dnf.log"
install() {
	for a; do case $a in /*.rpm)
		name=${a##*/}; package=${name%%-[0-9]*}; version=${name#"$package"-}
		echo "${version%.*.rpm}" | sed 's/^0\.1\.5\./0.1.5^/' | tr -d '\n' >"$WORLD/state/$package" ;;
	esac; done
}
echo "(dnf speaks)"
case "${FAKE_DNF:-ok}" in
ok) install "$@" ;;
kwin-only) printf 6.8.6-1.fc45 >"$WORLD/state/kwin-libs"; exit 1 ;;
kwin-only-INT) printf 6.8.6-1.fc45 >"$WORLD/state/kwin-libs"; kill -INT "$(cat "$WORLD/pid")"; exit 1 ;;
ok-gone) install "$@"; kill "$(cat "$WORLD/reader.pid")" ;;
ok-*) install "$@"; kill "-${FAKE_DNF#ok-}" "$(cat "$WORLD/pid")" ;;
key-only) printf abc-1 >"$WORLD/state/gpg-pubkey"; exit 1 ;;
slow-answer) case "$*" in *--assumeno*) echo $$ >"$WORLD/stuck.pid"; exec sleep 60 ;; esac; exit 1 ;;
partly) for last; do :; done; install "$last"; exit 1 ;;
declined) case "$*" in *--assumeno*) ;; *) echo "Operation aborted by the user." >&2 ;; esac; exit 1 ;;
interrupted) kill -INT "$(cat "$WORLD/pid")"; exit 1 ;;
kwin | other)
	need="kwin-libs(x86-64) = 6.8.4"; [ "$FAKE_DNF" = kwin ] || need="libdrm.so.9"
	if [ "${LC_ALL:-}" != C ]; then echo "(the refusal in the language of the system)" >&2; exit 1; fi
	printf 'Failed to resolve the transaction:\nProblem: conflicting requests\n  - nothing provides %s needed by rekta-shell\n' "$need" >&2
	exit 1 ;;
esac
STUB
cat >bin/sudo <<'STUB'
#!/bin/sh
echo "$*" >>"$WORLD/sudo.log"
case ${FAKE_SUDO:-}:$1 in locked:-n) echo "sudo: a password is required" >&2; exit 1 ;; esac
[ "$1" != -n ] || shift
exec "$@"
STUB
cat >bin/curl <<'STUB'
#!/bin/sh
echo "$*" >>"$WORLD/curl.log"
case "${FAKE_CURL:-ok}:$*" in
net:*) echo "curl: (6) Could not resolve host: api.github.com" >&2; exit 6 ;;
limit:*) echo "curl: (22) The requested URL returned error: ${FAKE_STATUS:-403}" >&2; exit 22 ;;
full:*.rpm*) echo "curl: (23) Failure writing output to destination" >&2; exit 23 ;;
broken:*) echo "curl: (22) The requested URL returned error: 502" >&2; exit 22 ;;
lost:*.rpm*) printf 'curl: (28) Operation too slow\n%s\n' "$WORLD/tmp/x/rekta-shell-1.rpm" >&2; exit 28 ;;
slow:*.rpm*)
	for a; do case $a in /*.rpm) first=$a; break ;; esac; done
	head -c 2100000 /dev/zero >"$first"
	echo $$ >"$WORLD/stuck.pid"
	[ -n "${FAKE_SECONDS:-}" ] || exec sleep 60
	sleep "$FAKE_SECONDS" ;;
esac
exec "$REAL_CURL" "$@"
STUB
# shellcheck disable=SC2016 # the stand-in reads it
printf '#!/bin/sh\necho "${FAKE_UID:-1000}"\n' >bin/id
printf '#!/bin/sh\necho x86_64\n' >bin/uname
cp "$update" bin/rekta-update
chmod +x bin/*

export WORLD="$world" REAL_CURL="$real_curl" PATH="$world/bin:$PATH" TMPDIR="$world/tmp" REKTA_UPDATE_API="file://$world/api.json"
export SHELL=/bin/sh TERM=xterm-256color XDG_SESSION_DESKTOP=rekta
unset LC_ALL LC_MESSAGES LC_CTYPE NO_COLOR || :

have() { # <version of every package, or none>
	rm -f state/*
	printf 6.8.5-1.fc45 >state/kwin-libs
	[ "$1" != none ] || return 0
	for p in rekta-shell rekta-shell-backgrounds rekta-shell-fonts rekta-shell-plymouth; do printf %s "$1" >state/$p; done
	printf 0.3.2-1.rekta.qt612.fc45 >state/quickshell
}
german() { export LANG=de_DE.UTF-8; }
english() { export LANG=en_US.UTF-8; }

fail() { # <what is wrong>
	echo "FAILED: $case_name: $1" >&2
	cat screen out err >&2 2>/dev/null || :
	exit 1
}
keep() { { printf "=== %s (%s, exit %s)\n" "$case_name" "$LANG" "$status"; cat "$@"; echo; } >>"$record"; }
begin() { case_name=$1; shift; : >dnf.log; : >curl.log; : >sudo.log; rm -f stuck.pid screen out err; }
in_time() { [ "$status" -ne 124 ] || fail "it hung"; }
nothing_left() { [ -z "$(ls -A tmp)" ] || fail "files are left in the temporary directory"; }

# Runs in a terminal of $columns columns and leaves in screen what stands there at the end; raw keeps every byte.
in_terminal() { # <case> <arguments...>
	begin "$1"; shift
	status=0
	printf 'stty cols %s; echo $$ >"%s/pid"; exec %s "%s/bin/rekta-update" %s\n' "${columns:-80}" "$world" "$shell" "$world" "$*" >run
	timeout 40 script -qec "sh $world/run" /dev/null <"${keys:-/dev/null}" >raw || status=$?
	sed "s/$(printf '\r')\$//;s/.*$(printf '\r')$escape\[K//;s/$escape\[[0-9]*m//g" raw >screen
	in_time
	keep screen
	nothing_left
}
# Runs with out and err as files and no terminal at standard input.
in_pipe() { # <case> <arguments...>
	begin "$1"; shift
	status=0
	timeout 40 "$shell" bin/rekta-update "$@" </dev/null >out 2>err || status=$?
	in_time
	keep out err
	nothing_left
}
wait_until_stuck() { n=0; while [ ! -s stuck.pid ] && [ $n -lt 200 ]; do sleep 0.1; n=$((n + 1)); done; }
# Like in_pipe, with a signal to the whole process group once a stand-in stops. As with timeout and a closing terminal, the
# script gets it twice: with the group and from the timeout that started it.
signal_group() { # <case> <signal> <arguments...>
	begin "$1"
	signal=$2
	shift 2
	status=0
	setsid timeout --foreground 40 "$shell" bin/rekta-update "$@" </dev/null >out 2>err &
	group=$!
	wait_until_stuck
	kill "-$signal" "-$group"
	wait $group || status=$?
	in_time
	keep out err
	nothing_left
}
ends_with() { [ "$status" -eq "$1" ] || fail "it ended with $status, not $1"; }
says() { # <file>, the expected text on standard input
	cat >want
	diff want "$1" >&2 || fail "$1 differs"
}
# The end of a file, from the first line that holds the text.
from_line() { sed -n "/$1/,\$p" "$2" >tail_of; }
no_package_was_fetched() { ! grep -E '\.rpm' curl.log >&2 || fail "a package was fetched"; }
dnf_was_not_called() { [ ! -s dnf.log ] || fail "dnf was called"; }

make_release
publish "$english_notes$german_notes"

# --- up to date
have "$new"
german; in_terminal "up to date"; ends_with 0
says screen <<'WANT'
■ fertig  rekta ist aktuell: Fassung vom 24. Dezember.
WANT
no_package_was_fetched; dnf_was_not_called
english; in_terminal "up to date"; ends_with 0
says screen <<'WANT'
■ done    rekta is up to date: the version from 24 December.
WANT
grep -F "${escape}[32m■${escape}[39m" raw >/dev/null || fail "the square has no colour"

# --- an update from beginning to end
have "$old"
german; in_terminal "an update"; ends_with 0
says screen <<'WANT'
Für dich gibt es eine neue rekta: Fassung vom 24. Dezember.
Du hast die vom 22. Dezember.

Neu darin
  Der Start steigt in Wellen auf, alles bewegt sich im Takt deines Bildschirms,
  rekta hat eigene Klänge, Meta+V holt Kopiertes zurück, und deine Fenster
  können kacheln.
  Mehr: github.com/DerDaehne/rekta-shell/releases

So geht es weiter
  Ich lade 5 Pakete, 3,8 MB, und prüfe sie.
  Dann übernimmt dnf. Es fragt nach deinem Passwort und zeigt dir eine Liste.
  Erst wenn du dort zustimmst, ändert sich etwas.

■ fertig  5 Pakete geladen, alle Prüfsummen stimmen.

Jetzt übernimmt dnf. Dafür fragt sudo nach deinem Passwort.

(dnf speaks)

■ fertig  rekta ist auf dem Stand vom 24. Dezember.

Gleich übernehmen, deine Fenster bleiben offen:
  systemctl --user restart rekta-shell
Die Effekte der Fenster folgen, wenn du dich das nächste Mal anmeldest.
WANT
! grep -e '-y' dnf.log || fail "dnf was told yes without --yes"
have "$old"
english; in_terminal "an update"; ends_with 0
says screen <<'WANT'
There is a new rekta for you: the version from 24 December.
You have the one from 22 December.

What's new
  The Start rises in waves, everything moves at the pace of your screen, the
  shell has its own sounds, Meta+V brings back what you copied, and your windows
  can tile.
  More: github.com/DerDaehne/rekta-shell/releases

What happens next
  I'll download 5 packages, 3.8 MB, and check them.
  Then dnf takes over. It asks for your password and shows you a list. Nothing
  changes until you agree there.

■ done    5 packages downloaded, all checksums match.

Now dnf takes over. For that, sudo asks for your password.

(dnf speaks)

■ done    rekta is now the version from 24 December.

Use it right away, your windows stay open:
  systemctl --user restart rekta-shell
The window effects follow the next time you log in.
WANT

# --- a first install, and an update outside a rekta session, end with the login
have none
german; in_terminal "a first install"; ends_with 0
[ "$(sed -n 1,2p screen)" = "Für dich gibt es rekta: Fassung vom 24. Dezember." ] || fail "the greeting"
[ "$(tail -n 1 screen)" = 'Melde dich ab und wähle beim Anmelden „rekta“.' ] || fail "the last line"
have "$old"
english; XDG_SESSION_DESKTOP=KDE in_terminal "an update outside a rekta session"; ends_with 0
[ "$(tail -n 1 screen)" = 'Log out and pick "rekta" when you log in.' ] || fail "the last line"

# --- the living line shows how far the download is
have "$old"
german; FAKE_CURL=slow FAKE_SECONDS=1 in_terminal "the living line"; ends_with 0
have "$old"
grep -F "aktiv   2,1 von 3,8 MB  ━━━━━━━━━━━━━━━━━━━━━━──────────────────" raw >/dev/null || fail "no living line"
FAKE_CURL=slow FAKE_SECONDS=1 columns=50 in_terminal "the living line at 50 columns"; ends_with 0
have "$old"
grep -F "aktiv   2,1 von 3,8 MB  ━━━━━━━━━━────────" raw >/dev/null || fail "no short living line"

# --- dnf cannot: Fedora's KWin is newer
have "$old"
german; FAKE_DNF=kwin in_terminal "Fedora's KWin is newer"; ends_with 1
from_line "wartet" screen
says tail_of <<'WANT'
■ wartet  Diese Fassung passt noch nicht zu deinem Fedora.
Sie ist für KWin 6.8.4 gebaut, Fedora hat schon 6.8.5.
Nichts wurde geändert, deine rekta vom 22. Dezember läuft weiter.

Jeden Tag wird rekta für das neueste KWin neu gebaut. Versuch es morgen:
  rekta-update

Einzelheiten von dnf
  nothing provides kwin-libs(x86-64) = 6.8.4 needed by rekta-shell
WANT
english; FAKE_DNF=kwin in_terminal "Fedora's KWin is newer"; ends_with 1
from_line "waiting" screen
says tail_of <<'WANT'
■ waiting  This version doesn't fit your Fedora yet.
It was built for KWin 6.8.4, Fedora already has 6.8.5.
Nothing was changed, your rekta from 22 December keeps running.

rekta is built again for the newest KWin every day. Try again tomorrow:
  rekta-update

What dnf says
  nothing provides kwin-libs(x86-64) = 6.8.4 needed by rekta-shell
WANT

# --- another reason of dnf's stands alone, also when KWin is newer; an equal KWin is never blamed
german; FAKE_DNF=other in_terminal "dnf refuses for another reason"; ends_with 1
! grep -F "KWin" screen || fail "KWin is blamed"
grep -Fx "  nothing provides libdrm.so.9 needed by rekta-shell" screen >/dev/null || fail "the reason is missing"
printf 6.8.4-1.fc45 >state/kwin-libs
FAKE_DNF=kwin in_terminal "dnf refuses while KWin is the same"; ends_with 1
! grep -F "gebaut, Fedora hat" screen || fail "KWin is blamed"
have none
FAKE_DNF=kwin in_terminal "dnf refuses a first install"; ends_with 1
grep -Fx "Nichts wurde geändert." screen >/dev/null || fail "it does not say that nothing changed"
have "$old"
FAKE_DNF=declined in_terminal "a no to dnf"; ends_with 1
from_line "fehlgeschlagen" screen
says tail_of <<'WANT'
■ fehlgeschlagen  Es wurde nichts installiert. Der Grund steht darüber.
Deine rekta vom 22. Dezember läuft weiter. Noch einmal:
  rekta-update
WANT
english; FAKE_DNF=declined in_terminal "a no to dnf"; ends_with 1
from_line "failed" screen
says tail_of <<'WANT'
■ failed  Nothing was installed. The reason is above.
Your rekta from 22 December keeps running. To try again:
  rekta-update
WANT
! grep -e "--assumeno" sudo.log | grep -v "^-n " || fail "sudo may ask a second time"
german; FAKE_DNF=partly in_terminal "dnf stops half way"; ends_with 1
! grep -F "Nichts wurde geändert" screen || fail "it says that nothing changed"
grep -F "dnf ist nicht fertig geworden" screen >/dev/null || fail "it does not say that dnf stopped"
have "$old"
FAKE_DNF=kwin-only in_terminal "dnf renews only KWin and stops"; ends_with 1
from_line "fehlgeschlagen" screen
says tail_of <<'WANT'
■ fehlgeschlagen  dnf ist nicht fertig geworden. Der Grund steht darüber.
Etwas hat sich schon geändert. So geht es weiter:
  rekta-update
WANT
have "$old"
english; FAKE_DNF=kwin-only in_terminal "dnf renews only KWin and stops"; ends_with 1
from_line "failed" screen
says tail_of <<'WANT'
■ failed  dnf didn't finish. The reason is above.
Something has already changed. To go on:
  rekta-update
WANT

have "$old"
german; FAKE_DNF=key-only in_terminal "dnf only takes a signing key and stops"; ends_with 1
grep -F "Es wurde nichts installiert." screen >/dev/null || fail "a signing key counts as a change"
have "$new"
FAKE_DNF=partly in_terminal "--force installs a part again and stops" --force; ends_with 1
from_line "fehlgeschlagen" screen
says tail_of <<'WANT'
■ fehlgeschlagen  dnf ist nicht fertig geworden. Der Grund steht darüber.
Etwas hat sich schon geändert. So geht es weiter:
  rekta-update --force
WANT

# --- a new KWin series needs a new version of rekta, the daily rebuild does not bring it
have "$old"
printf 6.9.0-1.fc45 >state/kwin-libs
german; FAKE_DNF=kwin in_terminal "Fedora has a new KWin series"; ends_with 1
from_line "^Nichts" screen
says tail_of <<'WANT'
Nichts wurde geändert, deine rekta vom 22. Dezember läuft weiter.

Für KWin 6.9 braucht es eine neue Fassung von rekta. Sieh in ein paar Tagen
wieder nach:
  rekta-update

Einzelheiten von dnf
  nothing provides kwin-libs(x86-64) = 6.8.4 needed by rekta-shell
WANT
english; FAKE_DNF=kwin in_terminal "Fedora has a new KWin series"; ends_with 1
grep -Fx "KWin 6.9 needs a new version of rekta. Check again in a few days:" screen >/dev/null || fail "the advice is wrong"

# --- no network, GitHub's limit, a broken answer, a lost download
have "$old"
german; FAKE_CURL=net in_terminal "no network"; ends_with 1
says screen <<'WANT'
■ fehlgeschlagen  Ich erreiche github.com nicht.
Nichts wurde geändert. Sieh nach, ob du online bist, dann noch einmal:
  rekta-update

Einzelheiten
  curl: (6) Could not resolve host: api.github.com
WANT
grep -F "Ich frage bei GitHub nach." raw >/dev/null || fail "it waits without a word"
english; FAKE_CURL=net in_terminal "no network"; ends_with 1
says screen <<'WANT'
■ failed  I can't reach github.com.
Nothing was changed. Check that you're online, then try again:
  rekta-update

Details
  curl: (6) Could not resolve host: api.github.com
WANT
german; FAKE_CURL=limit in_terminal "GitHub's limit"; ends_with 1
says screen <<'WANT'
■ fehlgeschlagen  GitHub nimmt gerade keine Anfragen mehr an. Spätestens in
                  einer Stunde geht es wieder.
Nichts wurde geändert. Versuch es dann noch einmal:
  rekta-update

Einzelheiten
  curl: (22) The requested URL returned error: 403
WANT
english; FAKE_CURL=limit in_terminal "GitHub's limit"; ends_with 1
says screen <<'WANT'
■ failed  GitHub isn't taking any more requests right now. It works again within
          an hour.
Nothing was changed. Try again then:
  rekta-update

Details
  curl: (22) The requested URL returned error: 403
WANT
FAKE_CURL=limit FAKE_STATUS=429 in_terminal "GitHub's limit as 429"; ends_with 1
grep -F "GitHub isn't taking any more requests" screen >/dev/null || fail "the limit is not named"
FAKE_CURL=broken in_terminal "an error at GitHub"; ends_with 1
grep -F "GitHub answered with an error." screen >/dev/null || fail "the error is not named"
FAKE_CURL=lost in_terminal "a lost download"; ends_with 1
from_line "^Details" screen
says tail_of <<'WANT'
Details
  curl: (28) Operation too slow
  rekta-shell-1.rpm
WANT
dnf_was_not_called

# --- no room for the download, or no temporary directory at all
german; FAKE_CURL=full in_terminal "no room for the download"; ends_with 1
from_line "fehlgeschlagen" screen
# where the lines break depends on how long the path of the test's own directory is
paste -sd' ' tail_of >joined
says joined <<WANT
■ fehlgeschlagen  Ich kann das Geladene nicht speichern. Nichts wurde geändert. Sieh nach, ob es $world/tmp gibt und dort noch Platz ist, dann noch einmal:   rekta-update  Einzelheiten   curl: (23) Failure writing output to destination
WANT
TMPDIR=/nonexistent in_pipe "no temporary directory" --yes; ends_with 1
says err <<'WANT'
fehlgeschlagen  Ich kann das Geladene nicht speichern.
Nichts wurde geändert. Sieh nach, ob es /nonexistent gibt und dort noch Platz
ist, dann noch einmal:
  rekta-update
WANT
grep -x "result=failed" out >/dev/null || fail "no result"

# --- a wrong checksum
wrong_sum=$(printf tampered | sha256sum | cut -c1-64)
right_sum=$(sha256sum "release/$shell_rpm" | cut -c1-64)
short() { printf '%s…%s' "$(printf %s "$1" | cut -c1-4)" "$(printf %s "$1" | cut -c63-64)"; }
cp release/SHA256SUMS sums
printf tampered >"release/$shell_rpm"
german; in_terminal "a wrong checksum"; ends_with 1
from_line "fehlgeschlagen" screen
says tail_of <<WANT
■ fehlgeschlagen  Ein Paket ist nicht so angekommen, wie es veröffentlicht
                  wurde.
Ich habe alles Geladene gelöscht. Nichts wurde geändert.
Meist war nur die Übertragung gestört. Versuch es noch einmal:
  rekta-update
Passiert es wieder, installier nichts und melde es:
  github.com/DerDaehne/rekta-shell/issues

Einzelheiten
  $shell_rpm
  erwartet $(short "$right_sum")  bekommen $(short "$wrong_sum")
WANT
dnf_was_not_called
english; in_terminal "a wrong checksum"; ends_with 1
from_line "failed" screen
says tail_of <<WANT
■ failed  A package didn't arrive the way it was published.
I deleted everything I downloaded. Nothing was changed.
Usually it was just a bad connection. Try again:
  rekta-update
If it happens again, install nothing and report it:
  github.com/DerDaehne/rekta-shell/issues

Details
  $shell_rpm
  expected $(short "$right_sum")  got $(short "$wrong_sum")
WANT
make_release

# --- a checksum that is not there: the daily rebuild may be changing the release right now
grep -v fonts release/SHA256SUMS >sums; mv sums release/SHA256SUMS
german; in_terminal "no checksum for a package"; ends_with 1
from_line "fehlgeschlagen" screen
says tail_of <<WANT
■ fehlgeschlagen  Mir fehlt eine eindeutige Prüfsumme, also installiere ich
                  nichts.
Nichts wurde geändert. Versuch es in ein paar Minuten noch einmal:
  rekta-update
Passiert es wieder, melde es:
  github.com/DerDaehne/rekta-shell/issues

Einzelheiten
  rekta-shell-fonts-$file_version.noarch.rpm
WANT
mv release/SHA256SUMS sums; publish "$english_notes$german_notes"
english; in_pipe "a release without checksums" --yes; ends_with 1
says err <<'WANT'
There is a new rekta for you: the version from 24 December.
failed  A checksum is missing or not clear, so I'll install nothing.
Nothing was changed. Try again in a few minutes:
  rekta-update
If it happens again, report it:
  github.com/DerDaehne/rekta-shell/issues

Details
  SHA256SUMS
WANT
no_package_was_fetched; dnf_was_not_called
rm sums; make_release; publish "$english_notes$german_notes"

# --- Ctrl+C while it downloads: the word, 130, no curl and no file left
interrupt() { # <the key, or the signal for the script alone> <while what>
	rm -f stuck.pid keyboard
	mkfifo keyboard
	(
		exec 9>keyboard
		wait_until_stuck
		if [ "$1" = Ctrl+C ]; then printf '\003' >&9; else kill "-$1" "$(cat pid)"; fi
		sleep 1
	) &
	keys=keyboard in_terminal "$1 while $2"
	wait $!
	! kill -0 "$(cat stuck.pid)" 2>/dev/null || fail "a stand-in still runs"
	ends_with 130
}
german; FAKE_CURL=slow interrupt Ctrl+C "it downloads"; dnf_was_not_called
from_line "wartet" screen
says tail_of <<'WANT'
■ wartet  Abgebrochen. Nichts wurde geändert.
Wenn du weitermachen willst:
  rekta-update
WANT
english; FAKE_CURL=slow interrupt Ctrl+C "it downloads"; dnf_was_not_called
from_line "waiting" screen
says tail_of <<'WANT'
■ waiting  Stopped. Nothing was changed.
To go on:
  rekta-update
WANT
stopped_once() { [ "$(grep -cE 'Abgebrochen. Nichts wurde geändert.|Stopped. Nothing was changed.' "$1")" -eq 1 ] || fail "it does not say once how things stand"; }
for signal in TERM HUP; do FAKE_CURL=slow interrupt $signal "it downloads"; stopped_once screen; done
german; FAKE_DNF=interrupted in_terminal "Ctrl+C while dnf asks"; ends_with 130
stopped_once screen
FAKE_DNF=slow-answer interrupt Ctrl+C "dnf is asked for its reason"
stopped_once screen
FAKE_DNF=kwin-only-INT in_terminal "Ctrl+C while dnf installs"; ends_with 130
! grep -F "Nichts wurde geändert" screen || fail "it says that nothing changed"
grep -F "Etwas hat sich schon geändert." screen >/dev/null || fail "it does not say how things stand"
for signal in INT TERM HUP; do
	have "$old"
	FAKE_DNF=ok-$signal in_terminal "$signal while dnf finishes"; ends_with 0
	grep -Fx "■ fertig  rekta ist auf dem Stand vom 24. Dezember." screen >/dev/null || fail "no result"
done

# --- the terminal closes while dnf installs: the sentences cannot be written any more, the result still comes
have "$old"
begin "the terminal is gone after dnf"
mkfifo closing
cat closing >err &
echo $! >reader.pid
status=0
# without SIGPIPE a write to the lost reader fails like one to a closed terminal
(trap '' PIPE; FAKE_DNF=ok-gone exec timeout 40 "$shell" bin/rekta-update --yes </dev/null >out 2>closing) || status=$?
in_time; ends_with 0
grep -x "result=installed" out >/dev/null || fail "no result"

# --- a signal to the whole group ends in one sentence and one result, also when the release's own script runs
one_result() {
	ends_with 130
	says err <<'WANT'
Für dich gibt es eine neue rekta: Fassung vom 24. Dezember.
wartet  Abgebrochen. Nichts wurde geändert.
Wenn du weitermachen willst:
  rekta-update
WANT
	says out <<WANT
installed=$old
available=$new
result=stopped
WANT
}
cp bin/rekta-update release/
(cd release && sha256sum -- *.rpm rekta-update >SHA256SUMS)
publish "$english_notes$german_notes"
have "$old"
for signal in TERM HUP; do
	FAKE_CURL=slow signal_group "$signal to the group" "$signal" --yes; one_result
	FAKE_OWNED=1 FAKE_CURL=slow signal_group "$signal to the group after the renewal" "$signal" --yes; one_result
	[ "$(grep -c 'output [^ ]*/rekta-update ' curl.log)" -eq 1 ] || fail "the release's script was not fetched once"
done
FAKE_OWNED=1 FAKE_CURL=slow signal_group "TERM to the group with --json" TERM --yes --json; ends_with 130
[ "$(jq -r .result out)" = stopped ] || fail "not one object"
rm release/rekta-update; make_release; publish "$english_notes$german_notes"

# --- without a terminal: values on standard output, finished lines on standard error
have "$old"
german; in_pipe "in a pipe" --yes; ends_with 0
says err <<'WANT'
Für dich gibt es eine neue rekta: Fassung vom 24. Dezember.
fertig  5 Pakete geladen, alle Prüfsummen stimmen.
Jetzt übernimmt dnf.

(dnf speaks)

fertig  rekta ist auf dem Stand vom 24. Dezember.
WANT
says out <<WANT
installed=$new
available=$new
result=installed
WANT
grep -e '-y' dnf.log >/dev/null || fail "dnf was not told yes"
have "$old"
FAKE_CURL=slow FAKE_SECONDS=11 in_pipe "a slow download in a pipe" --yes; ends_with 0
grep -Fx "aktiv   2,1 von 3,8 MB" err >/dev/null || fail "it was silent for ten seconds"
! grep "$(printf '\r')" out err || fail "a line was rewritten"

have "$old"
in_pipe "in a pipe with --json" --yes --json; ends_with 0
[ "$(jq -r '"\(.installed) \(.available) \(.result)"' out)" = "$new $new installed" ] || fail "the object is wrong"
have none
in_pipe "nothing installed, with --json" --check --json; ends_with 100
[ "$(jq -c '[.installed, .result]' out)" = '[null,"available"]' ] || fail "the object is wrong"
have "$old"
FAKE_CURL=net in_pipe "no network in a pipe"; ends_with 1
says out <<WANT
installed=$old
available=
result=failed
WANT
FAKE_CURL=net in_pipe "no network with --json" --json; ends_with 1
[ "$(jq -c '[.available, .result]' out)" = '[null,"failed"]' ] || fail "the object is wrong"
FAKE_DNF=kwin in_pipe "refused in a pipe" --yes; ends_with 1
grep -x "result=refused" out >/dev/null || fail "the result is wrong"

# --- --json in a terminal: the object, and sentences without a living line
in_terminal "--json in a terminal" --json --check; ends_with 100
! grep "$escape" raw || fail "a control character with --json"
grep '^{' screen | jq -e '.result == "available"' >/dev/null || fail "no object"

# --- nobody there to answer
in_pipe "nobody there to answer"; ends_with 2
from_line "wartet" err
says tail_of <<'WANT'
wartet  dnf braucht eine Antwort, aber hier ist kein Terminal. Nichts wurde
        geändert.
Mit --yes stimmst du vorher zu:
  rekta-update --yes
WANT
grep -x "result=unanswered" out >/dev/null || fail "the result is wrong"
no_package_was_fetched; dnf_was_not_called
english; in_pipe "nobody there to answer"; ends_with 2
grep -F "dnf needs an answer, but there is no terminal here." err >/dev/null || fail "it does not say why"

have "$new"
german; in_pipe "nobody there to answer with --force" --force; ends_with 2
grep -Fx "  rekta-update --force --yes" err >/dev/null || fail "the command loses --force"

# --- --yes: sudo asks only in a terminal, and without one it never waits for a password
have "$old"
german; in_terminal "--yes in a terminal" --yes; ends_with 0
grep -Fx "  Dann übernimmt dnf. Es fragt nur nach deinem Passwort, denn mit --yes hast du" screen >/dev/null || fail "the plan"
! grep -e "^-n" sudo.log || fail "sudo may not ask"
have "$old"
FAKE_SUDO=locked in_pipe "--yes, no terminal and a password is needed" --yes; ends_with 2
from_line "^sudo:" err
says tail_of <<'WANT'
sudo: a password is required

wartet  sudo braucht dein Passwort, aber hier ist kein Terminal. Nichts wurde
        geändert.
Starte es in einem Terminal:
  rekta-update
WANT
grep -x "result=unanswered" out >/dev/null || fail "the result is wrong"
! grep -v -e "^-n" sudo.log || fail "sudo may wait for a password"
english; FAKE_SUDO=locked in_pipe "--yes, no terminal and a password is needed" --yes; ends_with 2
grep -F "sudo needs your password, but there is no terminal here." err >/dev/null || fail "it does not say why"

# --- root needs no sudo and hears of no password
german; FAKE_UID=0 in_terminal "as root"; ends_with 0
[ ! -s sudo.log ] || fail "sudo was called"
! grep -F "Passwort" screen || fail "it speaks of a password"
grep -Fx "  Dann übernimmt dnf." screen >/dev/null || fail "the plan"

# --- --check says what there is and fetches no package
have "$old"
german; in_terminal "--check" --check; ends_with 100
[ "$(tail -n 2 screen)" = "So holst du sie:
  rekta-update" ] || fail "the last lines"
no_package_was_fetched; dnf_was_not_called
have "$new"; in_pipe "--check, up to date" --check; ends_with 0
grep -x "result=current" out >/dev/null || fail "the result is wrong"

# --- what is due besides a new version
german
rm state/rekta-shell-fonts
in_terminal "a package is missing" --check; ends_with 100
[ "$(sed -n 1p screen)" = "Zu deiner rekta vom 24. Dezember kommt noch: rekta-shell-fonts." ] || fail "the first line"
have "$new"
in_terminal "--check with --force" --check --force; ends_with 100
says screen <<'WANT'
Deine rekta vom 24. Dezember ist aktuell. Mit --force kommt sie noch einmal.

So holst du sie:
  rekta-update --force
WANT
in_terminal "again with --force" --force; ends_with 0
[ "$(sed -n 1p screen)" = "Deine rekta vom 24. Dezember ist aktuell. Mit --force kommt sie noch einmal." ] || fail "the first line"
have "0.1.5^20261224.1034git307e07b-1.qt612.kwin6.8.3.fc45"
in_terminal "built again" --check; ends_with 100
[ "$(sed -n 1p screen)" = "Deine rekta vom 24. Dezember wurde für KWin 6.8.4 neu gebaut." ] || fail "the first line"
have "0.1.5^20261224.0800git082e33a-1.qt612.kwin6.8.4.fc45"
in_terminal "two versions of one day" --check
[ "$(sed -n 1,2p screen)" = "Für dich gibt es eine neue rekta: Fassung vom 24. Dezember, 10:34 UTC.
Du hast die vom 24. Dezember, 08:00 UTC." ] || fail "the first lines"
english
have 0.1.4-1.fc45
in_terminal "a version without a date" --check
[ "$(sed -n 2p screen)" = "You have version 0.1.4." ] || fail "the second line"

# --- a package somebody removed stays away, and an update leaves it out; a first install takes it, but never the tiling
have "$new"; rm state/rekta-shell-plymouth
in_terminal "without the boot splash" --check; ends_with 0
have "$old"; rm state/rekta-shell-plymouth
in_terminal "an update without the boot splash"; ends_with 0
! grep -E "plymouth|krohnkite" curl.log dnf.log screen || fail "a removed package came back"
[ -s state/rekta-shell-fonts ] || fail "a required package is missing"
have none; in_terminal "the packages of a first install"
grep plymouth dnf.log >/dev/null || fail "the boot splash is missing"
! grep krohnkite dnf.log || fail "tiling was switched on"

# --- a dnf that was broken off left two versions: the update goes on, whichever rpm names first
for both in "$old $new" "$new $old"; do
	have "$old"
	printf '%s\n' "${both% *}" "${both#* }" >state/rekta-shell
	in_pipe "two versions installed" --check; ends_with 100
	grep -Fx "installed=$old" out >/dev/null || fail "the installed version is wrong"
done

# --- how it looks: 50 columns, --plain, NO_COLOR, a dumb terminal, no UTF-8
have "$old"
german; columns=50 in_terminal "at 50 columns"; ends_with 0
LC_ALL=C awk '{ gsub(/[\200-\277]/, ""); if (length($0) > 50) { print; wide = 1 } } END { exit wide }' screen >&2 || fail "a line is wider than the terminal"
grep -Fx "  Der Start steigt in Wellen auf, alles bewegt" screen >/dev/null || fail "a line breaks at the wrong place"
grep -Fx "          stimmen." screen >/dev/null || fail "a following line does not stand below the first"
no_escape() { ! grep "$escape" raw >/dev/null || fail "an escape character"; ! grep -F "■" raw >/dev/null || fail "a square"; }
have "$old"; in_terminal "--plain" --plain; no_escape
have "$old"; TERM=dumb in_terminal "a dumb terminal"; no_escape
have "$old"; NO_COLOR=1 in_terminal "NO_COLOR"
! grep "$escape\[[0-9]*m" raw || fail "a colour"
! grep -F "■" raw >/dev/null || fail "a square"
have "$old"; LC_ALL=C FAKE_CURL=slow FAKE_SECONDS=1 in_terminal "without UTF-8"
grep -F "active  2.1 of 3.8 MB  ######################------------------" raw >/dev/null || fail "no plain bar"
! LC_ALL=C grep "$(printf '[\200-\377]')" raw || fail "a character outside ASCII"

# --- the language: LC_ALL before LC_MESSAGES before LANG
have "$new"
speaks() { grep -F "$1" screen >/dev/null || fail "the wrong language"; }
english; LC_MESSAGES=de_AT.UTF-8 in_terminal "LC_MESSAGES before LANG"; speaks "ist aktuell"
german; LC_ALL=en_US.UTF-8 in_terminal "LC_ALL before LANG"; speaks "is up to date"

# --- the notes of a release: the English paragraph where the German one is missing, the hint for Fedora, no control character
have "$old"
publish "$english_notes
## Before you update on Fedora
- Turn the other source
  off first (#12) (#345)
- Second

## Shell
- Not shown
"
german; in_terminal "notes without a German paragraph" --check
grep -F "The Start rises in waves" screen >/dev/null || fail "the English paragraph is missing"
grep -Fx "  - Turn the other source off first" screen >/dev/null || fail "the hint is missing"
! grep -F "Not shown" screen || fail "a section too many"
publish "$english_notes$german_notes
- Schalte zuerst die andere
  Quelle ab (#12)

## Before you update on Fedora
- Turn the other source off first
"
in_terminal "the hint in German" --check
from_line "^Neu darin" screen
says tail_of <<'WANT'
Neu darin
  Der Start steigt in Wellen auf, alles bewegt sich im Takt deines Bildschirms,
  rekta hat eigene Klänge, Meta+V holt Kopiertes zurück, und deine Fenster
  können kacheln.
  Mehr: github.com/DerDaehne/rekta-shell/releases

Vor dem Update
  - Schalte zuerst die andere Quelle ab

So holst du sie:
  rekta-update
WANT
english; in_terminal "the hint in English" --check
grep -Fx "  - Turn the other source off first" screen >/dev/null || fail "the hint is missing"
publish "$(printf 'title\n\nA\033[31mred\033]0;t\007 \302\2332J@1@2line "quoted" back\\slash\n')"
# bytes that jq would repair, and that make a control character once the one between them is gone
LC_ALL=C sed "s/@1/$(printf '\302\002\2333J')/;s/@2/$(printf '\302\302\233\2334J')/" api.json >raw.json
mv raw.json api.json
english; in_terminal "notes with control characters" --check --plain
! LC_ALL=C grep "$(printf '[\001-\010\013\014\016-\037\177\302]')" raw || fail "a control character"
grep -F '"quoted" back\slash' screen >/dev/null || fail "the text is damaged"

# --- a tag that is no version, in a release without packages
printf '[{"tag_name": "nightly\033 x", "assets": [], "body": null}]' >api.json
in_pipe "a tag that is no version" --yes; ends_with 1
grep -Fx "failed  I can't find any packages for Fedora in version nightly x. Nothing was" err >/dev/null || fail "the release is not named"

# --- a wrong call
in_pipe "an unknown option" --frobnicate; ends_with 2
grep -F "I don't know the option --frobnicate." err >/dev/null || fail "the option is not named"
german; in_pipe "help" --help; ends_with 0
grep -F "Aufruf: rekta-update" out >/dev/null || fail "no German help"

echo "rekta-update: every case holds ($shell)"
