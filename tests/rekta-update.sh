#!/bin/sh
# Runs rekta-update with stand-ins and compares every word it says: rekta-update.sh <the script> [<shell>] [<file for all outputs>]
# In the stand-in for curl, slow stops for FAKE_SECONDS, or until it is killed, after 2.1 MB.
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
-qf*) echo "file $last is not owned by any package"; exit 1 ;;
--eval*)
	set -- $(echo "$2" | sed "s/.*vercmp('\([^']*\)', '\([^']*\)').*/\1 \2/")
	if [ "$1" = "$2" ]; then echo 0; elif [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]; then echo 1; else echo -1; fi ;;
-q*)
	[ -f "$WORLD/state/$last" ] || { echo "package $last is not installed"; exit 1; }
	have=$(cat "$WORLD/state/$last")
	case "$*" in *release*) printf %s "$have" ;; *--qf*) printf %s "${have%-*}" ;; *) echo "$last-$have" ;; esac ;;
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
[ "$1" != -n ] || shift
exec "$@"
STUB
cat >bin/curl <<'STUB'
#!/bin/sh
echo "$*" >>"$WORLD/curl.log"
case "${FAKE_CURL:-ok}:$*" in
net:*) echo "curl: (6) Could not resolve host: api.github.com" >&2; exit 6 ;;
limit:*) echo "curl: (22) The requested URL returned error: 403" >&2; exit 22 ;;
broken:*) echo "curl: (22) The requested URL returned error: 502" >&2; exit 22 ;;
lost:*.rpm*) printf 'curl: (28) Operation too slow\n%s\n' "$WORLD/tmp/x/rekta-shell-1.rpm" >&2; exit 28 ;;
slow:*.rpm*)
	for a; do case $a in /*.rpm) first=$a; break ;; esac; done
	head -c 2100000 /dev/zero >"$first"
	echo $$ >"$WORLD/curl.pid"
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
begin() { case_name=$1; shift; : >dnf.log; : >curl.log; rm -f curl.pid screen out err; }
nothing_left() { [ -z "$(ls -A tmp)" ] || fail "files are left in the temporary directory"; }

# Runs in a terminal of $columns columns and leaves in screen what stands there at the end; raw keeps every byte.
in_terminal() { # <case> <arguments...>
	begin "$1"; shift
	status=0
	printf 'stty cols %s; echo $$ >"%s/pid"; exec %s "%s/bin/rekta-update" %s\n' "${columns:-80}" "$world" "$shell" "$world" "$*" >run
	script -qec "sh $world/run" /dev/null <"${keys:-/dev/null}" >raw || status=$?
	sed "s/$(printf '\r')\$//;s/.*$(printf '\r')$escape\[K//;s/$escape\[[0-9]*m//g" raw >screen
	keep screen
	nothing_left
}
# Runs with out and err as files and no terminal at standard input.
in_pipe() { # <case> <arguments...>
	begin "$1"; shift
	status=0
	$shell bin/rekta-update "$@" </dev/null >out 2>err || status=$?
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
■ done    rekta is up to date: the version of 24 December.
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
There is a new rekta for you: the version of 24 December.
You have the one of 22 December.

What's new
  The Start rises in waves, everything moves at the pace of your screen, the
  shell has its own sounds, Meta+V brings back what you copied, and your windows
  can tile.
  More: github.com/DerDaehne/rekta-shell/releases

What happens next
  I'll download 5 packages, 3.8 MB, and check them.
  Then dnf takes over. It asks for your password and shows you a list. Nothing
  changes until you agree there.

■ done    5 packages downloaded, every checksum is right.

Now dnf takes over. For that, sudo asks for your password.

(dnf speaks)

■ done    rekta is at the version of 24 December.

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
Nothing was changed, your rekta of 22 December keeps running.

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
■ fehlgeschlagen  dnf hat nichts installiert. Was es dazu sagt, steht darüber.
Nichts wurde geändert, deine rekta vom 22. Dezember läuft weiter. Willst du es
noch einmal versuchen:
  rekta-update
WANT
FAKE_DNF=partly in_terminal "dnf stops half way"; ends_with 1
! grep -F "Nichts wurde geändert" screen || fail "it says that nothing changed"
grep -F "dnf ist nicht fertig geworden" screen >/dev/null || fail "it does not say that dnf stopped"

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
■ fehlgeschlagen  GitHub nimmt gerade keine Anfragen mehr an. In einer Stunde
                  geht es wieder.
Nichts wurde geändert. Versuch es dann noch einmal:
  rekta-update

Einzelheiten
  curl: (22) The requested URL returned error: 403
WANT
english; FAKE_CURL=limit in_terminal "GitHub's limit"; ends_with 1
says screen <<'WANT'
■ failed  GitHub isn't taking any more requests right now. It works again in an
          hour.
Nothing was changed. Try again then:
  rekta-update

Details
  curl: (22) The requested URL returned error: 403
WANT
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
Usually only the transfer was disturbed. Try again:
  rekta-update
If it happens again, install nothing and report it:
  github.com/DerDaehne/rekta-shell/issues

Details
  $shell_rpm
  expected $(short "$right_sum")  got $(short "$wrong_sum")
WANT
make_release

# --- Ctrl+C while it downloads: the word, 130, no curl and no file left
interrupt() { # <the key, or the signal for the script alone>
	rm -f curl.pid keyboard
	mkfifo keyboard
	(
		exec 9>keyboard
		n=0
		while [ ! -s curl.pid ] && [ $n -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
		if [ "$1" = Ctrl+C ]; then printf '\003' >&9; else kill "-$1" "$(cat pid)"; fi
		sleep 1
	) &
	FAKE_CURL=slow keys=keyboard in_terminal "$1 while it downloads"
	wait $!
	! kill -0 "$(cat curl.pid)" 2>/dev/null || fail "curl still runs"
	ends_with 130
	dnf_was_not_called
}
german; interrupt Ctrl+C
from_line "wartet" screen
says tail_of <<'WANT'
■ wartet  Du hast abgebrochen. Nichts wurde geändert.
Wenn du weitermachen willst:
  rekta-update
WANT
english; interrupt Ctrl+C
from_line "waiting" screen
says tail_of <<'WANT'
■ waiting  You stopped it. Nothing was changed.
To go on:
  rekta-update
WANT
interrupt TERM
german; FAKE_DNF=interrupted in_terminal "Ctrl+C while dnf asks"; ends_with 130
grep -F "Du hast abgebrochen. Nichts wurde geändert." screen >/dev/null || fail "it does not say how things stand"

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
wartet  Hier kann niemand dnf antworten. Nichts wurde geändert.
Mit --yes stimmst du vorher zu:
  rekta-update --yes
WANT
grep -x "result=unanswered" out >/dev/null || fail "the result is wrong"
no_package_was_fetched; dnf_was_not_called
english; in_pipe "nobody there to answer"; ends_with 2
grep -F "Nobody is here to answer dnf. Nothing was changed." err >/dev/null || fail "it does not say why"

# --- --check says what there is and fetches no package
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
in_terminal "again with --force" --force; ends_with 0
[ "$(sed -n 1p screen)" = "Ich installiere deine rekta vom 24. Dezember noch einmal." ] || fail "the first line"
have "0.1.5^20261224.1034git307e07b-1.qt612.kwin6.8.3.fc45"
in_terminal "built again" --check; ends_with 100
[ "$(sed -n 1p screen)" = "Deine rekta vom 24. Dezember wurde für KWin 6.8.4 neu gebaut." ] || fail "the first line"
have "0.1.5^20261224.0800git082e33a-1.qt612.kwin6.8.4.fc45"
in_terminal "two versions of one day" --check
[ "$(sed -n 1,2p screen)" = "Für dich gibt es eine neue rekta: Fassung vom 24. Dezember, 10:34 UTC.
Du hast die vom 24. Dezember, 08:00 UTC." ] || fail "the first lines"
have "0.1.5^20251224.0800git082e33a-1.qt612.kwin6.8.4.fc45"
english; in_terminal "versions of two years" --check
[ "$(sed -n 1,2p screen)" = "There is a new rekta for you: the version of 24 December 2026.
You have the one of 24 December 2025." ] || fail "the first lines"
have 0.1.4-1.fc45
in_terminal "a version without a date" --check
[ "$(sed -n 2p screen)" = "You have the one numbered 0.1.4." ] || fail "the second line"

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
  off first
- Second

## Shell
- Not shown
"
german; in_terminal "notes without a German paragraph" --check
grep -F "The Start rises in waves" screen >/dev/null || fail "the English paragraph is missing"
grep -Fx "  - Turn the other source off first" screen >/dev/null || fail "the hint is missing"
! grep -F "Not shown" screen || fail "a section too many"
publish "$(printf 'title\n\nA\033[31mred\033]0;t\007 \302\2332Jline "quoted" back\\slash\n')"
english; in_terminal "notes with control characters" --check --plain
! LC_ALL=C grep "$(printf '[\001-\010\013\014\016-\037\177\302]')" raw || fail "a control character"
grep -F '"quoted" back\slash' screen >/dev/null || fail "the text is damaged"

# --- a wrong call
in_pipe "an unknown option" --frobnicate; ends_with 2
grep -F "I don't know the option --frobnicate." err >/dev/null || fail "the option is not named"
german; in_pipe "help" --help; ends_with 0
grep -F "Aufruf: rekta-update" out >/dev/null || fail "no German help"

echo "rekta-update: every case holds ($shell)"
