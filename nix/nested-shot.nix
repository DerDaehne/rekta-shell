{
  writeShellApplication,
  coreutils,
  util-linux,
  kdePackages,
  screenshooter ? "${kdePackages.spectacle}/bin/spectacle",
  memoryLimitMiB ? 2048,
  timeLimitSeconds ? 20,
}:

# Saves the whole nested desktop as a PNG, through KWin's own screenshot interface (KWin offers clients no screencopy).
# spectacle can hang and grow until the machine swaps, so it runs under limits of its own, which need no systemd.
writeShellApplication {
  name = "rekta-nested-shot";
  runtimeInputs = [
    coreutils
    util-linux
  ];
  text = ''
    file="$(realpath -m "''${1:?usage: rekta-nested-shot <file.png>}")"
    shopt -s nullglob
    sessions=("''${TMPDIR:-/tmp}"/rekta-nested.*/session.env)
    if [ "''${#sessions[@]}" -ne 1 ]; then
      echo "rekta-nested-shot: expected one running nested session (nix run .#nested), found ''${#sessions[@]}" >&2
      exit 1
    fi

    # One picture at a time per session; every holder of the lock ends within the time limit.
    exec 9>"''${sessions[0]%/*}/shot.lock"
    flock 9

    mkdir -p "''${file%/*}"
    # The picture appears under its name only once it is whole.
    part="$(mktemp -d "''${file%/*}/.rekta-nested-shot.XXXXXX")"
    shooter=""
    cleanup() {
      if [ -n "$shooter" ]; then kill -KILL "$shooter" 2>/dev/null || true; fi
      rm -rf "$part"
    }
    trap cleanup EXIT

    resident_kib() {
      local key value total=0
      while read -r key value _; do
        case $key in VmRSS: | VmSwap:) total=$((total + value)) ;; esac
      done 2>/dev/null <"/proc/$1/status" || true
      echo "$total"
    }

    # Sets broken_limit and returns once a limit is broken or the program has ended.
    broken_limit=""
    watch_limits() {
      local deadline=$((SECONDS + ${toString timeLimitSeconds}))
      while kill -0 "$shooter" 2>/dev/null; do
        if [ "$(resident_kib "$shooter")" -gt ${toString (memoryLimitMiB * 1024)} ]; then
          broken_limit="used more than ${toString memoryLimitMiB} MiB of memory"
          return
        fi
        if [ "$SECONDS" -ge "$deadline" ]; then
          broken_limit="took longer than ${toString timeLimitSeconds} s"
          return
        fi
        sleep 0.1
      done
    }

    # The session's own environment only, so spectacle neither loads the desktop's plugins nor talks to its bus.
    mapfile -t session <"''${sessions[0]}"
    # pdeathsig: spectacle also ends when this tool is killed outright and can watch no limit any more.
    setpriv --pdeathsig KILL env -i "''${session[@]}" QT_QPA_PLATFORM=wayland \
      ${screenshooter} --background --nonotify --fullscreen --output "$part/''${file##*/}" 9>&- &
    shooter=$!
    watch_limits
    if [ -n "$broken_limit" ]; then
      echo "rekta-nested-shot: spectacle $broken_limit and was ended; no picture was written" >&2
      exit 1
    fi
    status=0
    wait "$shooter" || status=$?
    shooter=""
    if [ "$status" -ne 0 ] || [ ! -s "$part/''${file##*/}" ]; then
      echo "rekta-nested-shot: spectacle ended with status $status and no picture was written" >&2
      exit 1
    fi
    mv "$part/''${file##*/}" "$file"
    echo "$file"
  '';
}
