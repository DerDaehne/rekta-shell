#!/bin/sh
# Plays one sound and ends: a notification's own, else the figure Rekta gives the event, so a toast never stays silent.
#   play-sound.sh <theme> <figure> [<own name> <own file> [<KDE program> <KDE event>]]    (empty: there is none)
theme=$1 figure=$2 name=${3-} file=${4-} program=${5-} event=${6-}
# Seconds a sound may last: a notification's file is a stranger's, and an audio server may hang.
limit=10
person=${XDG_CONFIG_HOME:-$HOME/.config}/$program.notifyrc
data=${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}
IFS=:

# Never cached: the audio server would keep a sound by its name alone, also once another theme is chosen.
canberra() {
	timeout -k 1 "$limit" canberra-gtk-play "--property=canberra.xdg-theme.name=$theme" --cache-control=never "$@"
}

# Whether the notification's own sound played; one stopped at the limit did.
own_played() {
	# A pipe or a device could be read for ever.
	[ -f "$file" ] || file=
	[ -n "$name$file" ] || return
	canberra ${name:+"--id=$name"} ${file:+"--file=$file"}
	case $? in 0 | 124 | 137) ;; *) return 1 ;; esac
}

# Prints the value of a key in the event's group of the first given notifyrc that has it.
entry() {
	key=$1
	shift
	for rc; do
		[ ! -r "$rc" ] || ! entry_in "$rc" || return 0
	done
	return 1
}

entry_in() {
	in_event=
	while IFS= read -r line || [ -n "$line" ]; do
		case $line in
		"[Event/$event]") in_event=1 ;;
		"["*) in_event= ;;
		"$key="*) [ -z "$in_event" ] || { printf '%s' "${line#*=}"; return 0; } ;;
		esac
	done <"$1"
	return 1
}

# Prints the sound KNotifications plays for the event by these files (knotificationmanager.cpp, notifybyaudio.cpp).
kde_sound() {
	case "|$(entry Action "$@")|" in *"|Sound|"*) entry Sound "$@" ;; esac
}

# Whether the first file for a name, cut at each last dash, in a directory is a sound: 0, disabled: 1, none: 2.
sound_in() {
	part=$2
	while :; do
		[ ! -e "$1/$part.disabled" ] || return 1
		for suffix in oga ogg wav; do
			[ ! -e "$1/$part.$suffix" ] || return 0
		done
		case $part in ?*-*) part=${part%-*} ;; *) return 2 ;; esac
	done
}

# Prints the themes the theme inherits, a colon after each.
inherited() {
	for dir in $data; do
		[ -r "$dir/sounds/$theme/index.theme" ] || continue
		while IFS= read -r line || [ -n "$line" ]; do
			case $line in Inherits=*) list=${line#*=}, ;; *) continue ;; esac
			while [ -n "$list" ]; do
				printf '%s:' "${list%%,*}"
				list=${list#*,}
			done
		done <"$dir/sounds/$theme/index.theme"
	done
}

# Whether the theme has a sound, looked for as libcanberra does (sound-theme-spec.c).
# ponytail: themes a theme inherits count one level deep, and sounds of one language not at all; follow them once a theme needs it.
theme_has() {
	for each in $theme $(inherited) freedesktop; do
		for dir in $data; do
			sound_in "$dir/sounds/$each/stereo" "$1"
			found=$?
			[ "$found" = 2 ] || return "$found"
		done
	done
	# KNotifications also takes a file, by its path or one under sounds.
	[ ! -f "$1" ] || return 0
	for dir in $data; do
		[ ! -f "$dir/sounds/$1" ] || return 0
	done
	return 1
}

# Whether the KDE program sees to the event's sound itself, of which it tells the notification server nothing: it plays it,
# or the person turned it off.
kde_decides() {
	[ -n "$program" ] || return
	set --
	for dir in $data; do
		set -- "$@" "$dir/knotifications6/$program.notifyrc" "$dir/knotifications5/$program.notifyrc"
	done
	sound=$(kde_sound "$person" "$@")
	if [ -n "$sound" ]; then
		theme_has "$sound"
		return
	fi
	[ -n "$(kde_sound "$@")" ]
}

own_played || kde_decides || canberra "--id=$figure"
