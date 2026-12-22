#!/bin/sh
# Tests shell/Notices/play-sound.sh in a new directory, with a stand-in for canberra-gtk-play: play-sound.sh <the script>
set -eu
script=$1
cd "$(mktemp -d)"
mkdir -p bin config "data one/knotifications6" "data one/sounds/rekta/stereo" two/knotifications6 two/knotifications5 \
	two/sounds/freedesktop/stereo two/sounds/child/stereo two/sounds/parent/stereo
touch "data one/sounds/rekta/stereo/message.wav" "data one/sounds/rekta/stereo/dialog.disabled" \
	two/sounds/freedesktop/stereo/dialog-warning.oga two/sounds/freedesktop/stereo/phone.oga two/sounds/parent/stereo/low.ogg \
	two/sounds/old.wav own.oga
printf '[Sound Theme]\nInherits=other,parent\n' > two/sounds/child/index.theme
mkfifo pipe

# Plays message-*, phone and any file; every other name fails as a sound the theme lacks. A file named hang never ends.
cat > bin/canberra-gtk-play <<'PLAY'
#!/bin/sh
printf '%s\n' "$*" >> calls
case "$*" in
*--file=*/hang) exec sleep 60 ;;
*--id=message*|*--file=*|*--id=dialog-error*) exit 0 ;;
esac
exit 1
PLAY
chmod +x bin/canberra-gtk-play

rc() { # <event> <key=value> ...
	printf '[Event/%s]\n' "$1"
	shift
	printf '%s\n' "$@"
}
{
	printf '[Global]\nAction=Sound\nSound=message\n'
	rc 'new mail' Name=New 'Name[de]=Neu' Sound=message-new-email 'Action=Popup|Sound'
	rc quiet Action=Popup Sound=message
	rc unnamed 'Action=Popup|Sound' Sound=
	rc like 'Action=Popup|SoundLoop' Sound=message
	rc turned-off 'Action=Popup|Sound' Sound=message
	rc all-off 'Action=Popup|Sound' Sound=message
	rc unset 'Action=Popup|Sound' Sound=message
	rc warned 'Action=Popup|Sound' Sound=dialog-warning
	rc low 'Action=Popup|Sound' Sound=battery-low
	rc fallback 'Action=Popup|Sound' Sound=phone-incoming-call
	rc file 'Action=Popup|Sound' "Sound=$PWD/own.oga"
	rc old-file 'Action=Popup|Sound' Sound=old.wav
	rc inherited 'Action=Popup|Sound' Sound=low-battery
	rc 'Trash: emptied' 'Action=Popup|Sound' Sound=message
} > "data one/knotifications6/mail.notifyrc"
printf '[Event/last]\nSound=message\nAction=Sound' > two/knotifications6/last.notifyrc
rc old 'Action=Popup|Sound' Sound=message > two/knotifications5/kf5.notifyrc
{
	rc turned-off Action=Popup
	rc all-off Action=
	rc unset Sound=
	rc quiet 'Action=Popup|Sound'
} > config/mail.notifyrc

# expect <why> <the sounds asked for, space-separated> <argument> ...
expect() {
	why=$1 expected=$2
	shift 2
	: > calls
	env -i PATH="$PWD/bin:$PATH" XDG_CONFIG_HOME="$PWD/config" XDG_DATA_HOME="$PWD/home" \
		XDG_DATA_DIRS="$PWD/data one:$PWD/two" /bin/sh "$script" "$@" || true
	asked=$(sed 's/^--property=canberra.xdg-theme.name=[a-z]* --cache-control=never //' calls | paste -sd ' ' -)
	[ "$asked" = "$expected" ] || { echo "$why: asked for '$asked', expected '$expected'" >&2; exit 1; }
}
figure=--id=message-new-instant
own() { expect "$1" "$2" rekta message-new-instant "$3" "$4"; }
kde() { expect "$1" "$2" "${5:-rekta}" message-new-instant '' '' "$3" "$4"; }

expect 'a figure alone' --id=dialog-error rekta dialog-error
grep -qx -- '--property=canberra.xdg-theme.name=rekta --cache-control=never --id=dialog-error' calls
own 'an own sound that plays is the only one' --id=message-new-email message-new-email ''
own 'an own sound that fails gives way to the figure' "--id=dialog-information $figure" dialog-information ''
own 'an own file plays' "--file=$PWD/own.oga" '' "$PWD/own.oga"
own 'a name and a file go together' "--id=message --file=$PWD/own.oga" message "$PWD/own.oga"
own 'a pipe is never opened' "$figure" '' "$PWD/pipe"
own 'a missing file gives way to the figure' "$figure" '' "$PWD/none.oga"

kde 'the program plays its own' '' mail 'new mail'
kde 'the last line has no line end' '' last last
kde 'the person turned the sound on' '' mail quiet
kde 'the event has a colon' '' mail 'Trash: emptied'
kde 'the program is one of KF5' '' kf5 old
kde 'the program names a file' '' mail file
kde 'the program names a file under sounds' '' mail old-file
kde 'the fallback theme has the sound' '' mail fallback
kde 'an inherited theme has the sound' '' mail inherited child
kde 'the theme does not have the inherited sound' "$figure" mail inherited
kde 'the theme silences that sound' "$figure" mail warned
kde 'another theme has that sound' '' mail warned ocean
kde 'the theme has no such sound' "$figure" mail low
kde 'the person turned the sound off' '' mail turned-off
kde 'the person turned every action off' '' mail all-off
kde 'the person took the sound away' '' mail unset
kde 'a sound without a name plays nothing' "$figure" mail unnamed
kde 'an action of a longer name is no sound' "$figure" mail like
kde 'the event is not in the file' "$figure" mail unknown
kde 'the program has no file' "$figure" other last

touch hang
sed 's/^limit=10$/limit=1/' "$script" > short.sh
! cmp -s "$script" short.sh
script=$PWD/short.sh
before=$(date +%s)
own 'a sound without an end is stopped, and no figure follows' "--file=$PWD/hang" '' "$PWD/hang"
[ $(($(date +%s) - before)) -lt 20 ]
echo "play-sound: all passed"
