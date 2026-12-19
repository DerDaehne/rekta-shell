{
  lib,
  writeShellApplication,
  coreutils,
  fedoraVm,
}:

# Drives the Fedora VM through the boot splash's delivery over its serial console and QEMU monitor (FIFOs):
#   build  builds the RPMs inside the guest as CI does and keeps them on the disk;
#   proof  installs plymouth, the given packages and rekta-shell-plymouth, reboots without choosing a theme, then chooses rekta and reboots again,
#          with screendumps of both boots.
# The disk (--disk) keeps what the guest installed between the two; everything else lives only as long as the run.
writeShellApplication {
  name = "rekta-shell-fedora-boot-proof";
  runtimeInputs = [ coreutils ];
  text = ''
    usage="usage: fedora-boot-proof build|proof --disk FILE [--packages 'PKG ...'] [--out DIR] [--size WxH] [-- QEMU args]"
    step=''${1:?$usage}
    shift
    disk=""
    out=$PWD/boot-proof/fedora
    size=1280x800
    packages=plymouth-system-theme
    while [ $# -gt 0 ]; do
      case "$1" in
        --disk) disk=$(realpath -m "''${2:?$usage}"); shift 2 ;;
        --out) out=$(realpath -m "''${2:?$usage}"); shift 2 ;;
        --packages) packages="''${2?$usage}"; shift 2 ;;
        --size) size="''${2:?$usage}"; shift 2 ;;
        --) shift; break ;;
        *) echo "$usage" >&2; exit 1 ;;
      esac
    done
    [ -n "$disk" ] || { echo "$usage" >&2; exit 1; }
    [[ "$step" == build || "$step" == proof ]] || { echo "$usage" >&2; exit 1; }
    mkdir -p "$out"

    state=$(mktemp -d)
    pids=()
    stop() {
      kill "''${vm:-}" "''${pids[@]}" 2>/dev/null || true
      wait "''${vm:-}" "''${pids[@]}" 2>/dev/null || true
      rm -rf "$state"
    }
    trap stop EXIT
    trap 'exit 130' INT TERM

    mkfifo "$state"/{ser,mon}.{in,out}
    cat "$state/ser.out" > "$out/$step-serial.log" &
    pids+=($!)
    cat "$state/mon.out" > "$state/mon.log" &
    pids+=($!)

    ${lib.getExe fedoraVm} --disk "$disk" -serial pipe:"$state/ser" -monitor pipe:"$state/mon" \
      -device "virtio-vga,xres=''${size%x*},yres=''${size#*x}" "$@" <&- &
    vm=$!

    serial_log=$out/$step-serial.log
    monitor() { printf '%s\n' "$1" > "$state/mon.in"; }
    # What a wait looks for stands after the last thing sent: the log's size at that moment.
    sent_at=0
    serial() {
      sent_at=$(stat -c %s "$serial_log")
      printf '%s\r' "$1" > "$state/ser.in"
    }

    marks=0
    wait_for() {
      local text=$1 limit=$2 waited=0
      until tail -c +"$((sent_at + 1))" "$serial_log" | grep -a "$text" >/dev/null; do
        [ "$waited" -lt "$limit" ] || { echo "rekta-shell-fedora-boot-proof: no '$text' after $limit s" >&2; return 1; }
        sleep 1
        waited=$((waited + 1))
      done
    }

    # Runs a command in the guest and waits for its end; a mark with the exit status follows its output.
    guest() {
      marks=$((marks + 1))
      serial "$1; echo \"done-$marks-\$?\""
      wait_for "done-$marks-[0-9]" "''${2:-300}"
      grep -a "done-$marks-[0-9]" "$serial_log" | tail -1
    }

    # The monitor writes the file after the command returned: wait until its size stops growing.
    shot() {
      local file=$out/$1.png last=-1 size_now=0 waited=0
      rm -f "$file"
      monitor "screendump $file -f png"
      until [ "$size_now" -gt 0 ] && [ "$size_now" = "$last" ]; do
        [ "$waited" -lt 100 ] || return 1
        sleep 0.1
        waited=$((waited + 1))
        last=$size_now
        size_now=$(stat -c %s "$file" 2>/dev/null || echo 0)
      done
    }

    login() {
      wait_for "login:" 400
      serial rekta
      wait_for "Password:" 30
      serial rekta
      wait_for "rekta@" 60
      sleep 1
      serial 'export PAGER=cat SYSTEMD_PAGER=cat'
    }

    # Pictures every half second from the reboot command on, to the next login prompt.
    watch_boot() {
      local name=$1 n=0
      serial 'sudo systemctl reboot'
      while ! tail -c +"$((sent_at + 1))" "$serial_log" | grep -a 'login:' >/dev/null; do
        n=$((n + 1))
        shot "$(printf '%s-%03d' "$name" "$n")" || true
        sleep 0.5
        [ "$n" -lt 1200 ] || { echo "rekta-shell-fedora-boot-proof: no login after the reboot" >&2; return 1; }
      done
    }

    login
    case "$step" in
      build)
        # The source ISO is a git archive without .git; CI builds in a checkout.
        guest 'sudo dnf -y install git' 600
        guest 'rm -rf /var/tmp/src && cp -r /mnt/rekta/src /var/tmp/src && cd /var/tmp/src && git init -q && git add -A && git -c user.name=ci -c user.email=ci@example.com commit -qm source' 60
        guest 'cd /var/tmp/src && sudo env TMPDIR=/var/tmp sh packaging/fedora/ci-build.sh /var/tmp/rpms > /var/tmp/build.log 2>&1; tail -3 /var/tmp/build.log' 7200
        guest 'ls /var/tmp/rpms' 30
        ;;
      proof)
        guest 'date +%s > /var/tmp/proof-start' 30
        guest "sudo dnf -y install plymouth plymouth-scripts $packages" 900
        guest 'plymouth-set-default-theme; plymouth-set-default-theme --list' 30
        guest 'sudo dnf -y install /var/tmp/rpms/rekta-shell-plymouth-*.rpm' 900
        guest 'plymouth-set-default-theme; plymouth-set-default-theme --list; rpm -q --scripts rekta-shell-plymouth' 30
        # A serial console on the command line makes Plymouth show details, so the console stays on the screen alone.
        guest 'sudo grubby --update-kernel=ALL --remove-args="console=ttyS0,115200n8" --args="splash quiet"; sudo systemctl enable serial-getty@ttyS0; sudo dracut -f --regenerate-all' 600
        watch_boot 10-installed-no-theme-chosen
        login
        guest 'sudo plymouth-set-default-theme -R rekta; plymouth-set-default-theme; ls /sys/firmware/acpi/bgrt' 600
        watch_boot 20-theme-rekta
        login
        # The guest expands it.
        # shellcheck disable=SC2016
        guest 'systemctl is-failed plymouth-start; plymouth-set-default-theme; rpm -q plymouth-plugin-label; sudo coredumpctl list --no-pager --since "@$(cat /var/tmp/proof-start)" plymouthd' 30
        ;;
    esac
    serial 'sudo systemctl poweroff'
    wait "$vm" || true
  '';
}
