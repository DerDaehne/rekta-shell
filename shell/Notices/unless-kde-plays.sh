#!/bin/sh
# Runs a command unless the KDE program plays the event's sound itself: KNotifications plays what the program's notifyrc
# names and tells the notification server nothing of it (knotificationmanager.cpp, notifybyaudio.cpp).
#   unless-kde-plays.sh <program> <event> <command> [<argument> ...]
program=$1 event=$2
shift 2

# The value of a key in the event's group of one file.
value_in() {
	in_event=
	while IFS= read -r line || [ -n "$line" ]; do
		case $line in
		"[Event/$event]") in_event=1 ;;
		"["*) in_event= ;;
		"$2="?*) [ -z "$in_event" ] || { printf '%s' "${line#*=}"; return; } ;;
		esac
	done <"$1"
}

# The person's own choice comes before the program's file.
value() {
	IFS=:
	for file in "${XDG_CONFIG_HOME:-$HOME/.config}/$program.notifyrc" \
		$(for dir in ${XDG_DATA_HOME:-$HOME/.local/share} ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
			printf '%s:' "$dir/knotifications6/$program.notifyrc"
		done); do
		[ -r "$file" ] || continue
		found=$(value_in "$file" "$1")
		[ -z "$found" ] || { printf '%s' "$found"; return; }
	done
}

case "|$(value Action)|" in
*"|Sound|"*) [ -z "$(value Sound)" ] || exit 0 ;;
esac
exec "$@"
