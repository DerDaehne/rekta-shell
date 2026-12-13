{
  lib,
  writeShellApplication,
  writeShellScript,
  plymouth,
  xvfb,
  xwd,
  imagemagick,
  util-linux,
  coreutils,
}:

let
  # Plymouth as nixpkgs builds it loads its plugins from /run/plymouth/plugins, which only a booted system has.
  headless = plymouth.overrideAttrs (old: {
    mesonFlags =
      assert lib.elem "-Druntime-plugins=true" old.mesonFlags;
      map (
        flag: if flag == "-Druntime-plugins=true" then "-Druntime-plugins=false" else flag
      ) old.mesonFlags;
  });

  # Runs as root of a user namespace (plymouthd refuses other users) on the pty `script` gives it.
  inside = writeShellScript "rekta-plymouth-inside" ''
    export PATH=${
      lib.makeBinPath [
        headless
        xwd
        coreutils
      ]
    }
    ulimit -c 0
    plymouthd --no-daemon --debug --no-boot-log --mode=boot --tty="$1" \
      --kernel-command-line="splash plymouth.splash=$SPLASH" &
    daemon=$!
    for _ in $(seq 50); do plymouth --ping && break; sleep 0.2; done
    plymouth show-splash
    for _ in $(seq 100); do grep -aq "executing script file" "$WORK/run.out" && break; sleep 0.1; done
    sleep "$AT"
    for shot in $(seq "$SHOTS"); do
      xwd -root -silent -out "$WORK/shot-$shot.xwd"
      sleep 0.2
    done
    plymouth quit
    wait "$daemon" || true
  '';
in
writeShellApplication {
  name = "rekta-plymouth-shot";
  runtimeInputs = [
    xvfb
    imagemagick
    util-linux
    coreutils
  ];
  text = ''
    usage() {
      echo "usage: rekta-plymouth-shot <theme dir> <WxH> <out.png> [--logo FILE.bmp] [--scale N] [--heads] [--shots N] [--at SECONDS]" >&2
      echo "  Shows the theme in Plymouth's own X11 renderer on a virtual screen and saves what it draws; --shots N saves N pictures, 0.2 s apart" >&2
      echo "  (out-1.png, out-2.png, ...). --logo stands in for the firmware's logo, --heads for two screens, --scale for PLYMOUTH_FORCE_SCALE." >&2
      exit 2
    }
    [ $# -ge 3 ] || usage
    theme=$(realpath "$1") size=$2 out=$3
    shift 3
    logo=/nonexistent/logo scale="" heads="" shots=1 at=1
    while [ $# -gt 0 ]; do
      case $1 in
        --logo) logo=$(realpath "$2"); shift 2 ;;
        --scale) scale=$2; shift 2 ;;
        --heads) heads=1; shift ;;
        --shots) shots=$2; shift 2 ;;
        --at) at=$2; shift 2 ;;
        *) usage ;;
      esac
    done

    name=$(basename "$theme")
    work=$(mktemp -d)
    trap 'kill "$xvfb" 2>/dev/null || true; rm -rf "$work"' EXIT
    cp -r "$theme" "$work/$name"
    chmod -R u+w "$work/$name"
    up=$(printf '../%.0s' $(seq 12))
    sed -i "s|^ImageDir=.*|ImageDir=$work/$name|; s|^ScriptFile=.*|ScriptFile=$work/$name/$name.script|; s|^logo_file=.*|logo_file=$up''${logo#/}|" "$work/$name/$name.plymouth"
    cp "$work/$name/$name.plymouth" "$work/$name.plymouth"

    mkfifo "$work/display"
    Xvfb -displayfd 3 -screen 0 "''${size}x24" -nolisten tcp 3>"$work/display" >"$work/xvfb.log" 2>&1 &
    xvfb=$!
    read -r number <"$work/display"
    # plymouthd reads the theme as <themes dir>/<name>/<name>.plymouth, so ../ reach the copy from wherever that is.
    export WORK=$work DISPLAY=:$number HOME=$work SHOTS=$shots AT=$at
    export SPLASH="$up''${work#/}/$name"
    [ -z "$scale" ] || export PLYMOUTH_FORCE_SCALE=$scale
    [ -z "$heads" ] || export PLY_CREATE_FAKE_MULTI_HEAD_SETUP=1
    script -qfc "sh -c 'unshare -Ur ${inside} \$(tty)'" /dev/null >"$work/run.out" 2>&1 || true
    grep -aq "executing script file" "$work/run.out" || { echo "the theme never started:" >&2; tail -n 20 "$work/run.out" >&2; exit 1; }
    if grep -aq -e "Parse error" -e "Execution error" "$work/run.out"; then
      echo "the theme's script failed:" >&2
      grep -a -e "Parse error" -e "Execution error" "$work/run.out" >&2
      exit 1
    fi

    for shot in $(seq "$shots"); do
      target=$out
      [ "$shots" -eq 1 ] || target="''${out%.png}-$shot.png"
      magick "xwd:$work/shot-$shot.xwd" "$target"
    done
  '';
}
