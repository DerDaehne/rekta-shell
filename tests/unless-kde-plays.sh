#!/bin/sh
# Tests shell/Notices/unless-kde-plays.sh in a new directory: unless-kde-plays.sh <the script>
set -eu
script=$1
cd "$(mktemp -d)"
mkdir -p config "data one/knotifications6" two/knotifications6
cat > "data one/knotifications6/mail.notifyrc" <<RC
[Global]
IconName=mail
Action=Sound
Sound=global
[Event/new mail]
Name=New
Name[de]=Neu
Sound=message-new-email
Action=Popup|Sound
[Event/quiet]
Action=Popup
Sound=message-new-email
[Event/unnamed]
Action=Popup|Sound
Sound=
[Event/like]
Action=Popup|SoundLoop
Sound=bell
[Event/turned-off]
Action=Popup|Sound
Sound=bell
RC
printf '[Event/last]\nSound=bell\nAction=Sound' > two/knotifications6/last.notifyrc
printf '[Event/turned-off]\nAction=Popup\n[Event/quiet]\nAction=Popup|Sound\n' > config/mail.notifyrc

expect() {
	answer=$(env -i XDG_CONFIG_HOME="$PWD/config" XDG_DATA_HOME="$PWD/home" XDG_DATA_DIRS="$PWD/data one:$PWD/two" \
		/bin/sh "$script" "$2" "$3" /bin/sh -c 'printf "%s" "figure:$1:$2"' _ 'two words' '*')
	[ "$answer" = "$1" ] || { echo "$2/$3: got '$answer', expected '$1': $4" >&2; exit 1; }
}
figure='figure:two words:*'
expect '' mail 'new mail' 'the program plays its own'
expect "$figure" mail unnamed 'a sound without a name plays nothing'
expect "$figure" mail like 'an action of a longer name is no sound'
expect "$figure" mail unknown 'the event is not in the file'
expect "$figure" mail turned-off 'the person turned the sound off'
expect '' mail quiet 'the person turned the sound on, and the program names it'
expect '' last last 'the last line has no line end'
expect "$figure" other last 'the program has no file'
echo "unless-kde-plays: all passed"
