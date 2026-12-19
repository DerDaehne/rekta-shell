{
  lib,
  writeShellApplication,
  coreutils,
  cryptsetup,
  OVMF,
  vms,
}:

# Boots one of the boot-splash VMs headless and writes screendumps of the boot into a directory: the first picture, the
# passphrase prompt of the LUKS device, a wrong passphrase, the right one and the booted system. The VM, its LUKS image and
# the FIFOs for the serial console and the QEMU monitor live only as long as the run.
writeShellApplication {
  name = "rekta-shell-boot-vm";
  runtimeInputs = [
    coreutils
    cryptsetup
  ];
  text = ''
    usage="usage: boot-vm [--splash ${lib.concatStringsSep "|" (lib.attrNames vms)}] [--size WxH] [--efi] [--settle SECONDS] [--escape] [--append KERNEL_PARAMS] [--out DIR] [-- QEMU args]"
    if [[ ! -f shell/shell.qml || ! -f flake.nix ]]; then
      echo "rekta-shell-boot-vm: start it from the root of a rekta-shell checkout" >&2
      exit 1
    fi

    splash=spinner
    size=1280x800
    efi=""
    settle=5
    out=""
    append=""
    escape=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --splash) splash="''${2:?$usage}"; shift 2 ;;
        --size) size="''${2:?$usage}"; shift 2 ;;
        --efi) efi=1; shift ;;
        --settle) settle="''${2:?$usage}"; shift 2 ;;
        --escape) escape=1; shift ;;
        --append) append="''${2:?$usage}"; shift 2 ;;
        --out) out=$(realpath -m "''${2:?$usage}"); shift 2 ;;
        --) shift; break ;;
        *) echo "$usage" >&2; exit 1 ;;
      esac
    done

    declare -A vms=(${
      lib.concatStringsSep " " (lib.mapAttrsToList (name: vm: "[${name}]=${lib.getExe vm}") vms)
    })
    [ -n "''${vms[$splash]:-}" ] || { echo "$usage" >&2; exit 1; }
    [[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || { echo "$usage" >&2; exit 1; }
    firmware=bios
    [ -z "$efi" ] || firmware=efi
    out=''${out:-$PWD/boot-proof/$splash-$size-$firmware}
    mkdir -p "$out"

    state=$(mktemp -d)
    pids=()
    stop() {
      kill "''${qemu:-}" "''${pids[@]}" 2>/dev/null || true
      wait "''${qemu:-}" "''${pids[@]}" 2>/dev/null || true
      rm -rf "$state"
    }
    trap stop EXIT
    trap 'exit 130' INT TERM

    # A public test passphrase; the cheap key derivation keeps the prompt's check quick.
    passphrase=rekta
    truncate -s 32M "$state/luks.img"
    printf %s "$passphrase" | cryptsetup luksFormat --batch-mode --type luks2 --pbkdf pbkdf2 \
      --pbkdf-force-iterations 1000 --key-file=- "$state/luks.img"

    mkfifo "$state"/{ser,mon}.{in,out}
    cat "$state/ser.out" > "$out/serial.log" &
    pids+=($!)
    cat "$state/mon.out" > "$state/mon.log" &
    pids+=($!)

    firmware_args=()
    if [ -n "$efi" ]; then
      cp ${OVMF.variables} "$state/vars.fd"
      chmod u+w "$state/vars.fd"
      firmware_args=(
        -drive "if=pflash,format=raw,unit=0,readonly=on,file=${OVMF.firmware}"
        -drive "if=pflash,format=raw,unit=1,file=$state/vars.fd"
      )
    fi

    # An allow-list, so the host's run-vm variables never reach the VM.
    env -i QEMU_KERNEL_PARAMS="$append" HOME="$state" TMPDIR="$state" USE_TMPDIR=1 NIX_DISK_IMAGE="$state/disk.qcow2" LANG=C.UTF-8 \
      "''${vms[$splash]}" \
      -device "virtio-vga,xres=''${size%x*},yres=''${size#*x}" \
      -drive file="$state/luks.img",format=raw,if=none,id=luks \
      -device virtio-blk-pci,drive=luks,serial=LUKSPROOF \
      -serial pipe:"$state/ser" -monitor pipe:"$state/mon" \
      "''${firmware_args[@]}" "$@" <&- &
    qemu=$!

    monitor() { printf '%s\n' "$1" > "$state/mon.in"; }
    serial() { printf '%s\r' "$1" > "$state/ser.in"; }

    # The monitor writes the file after the command returned: wait until its size stops growing.
    dump() {
      local file=$1 format=$2 last=-1 size_now=0 waited=0
      rm -f "$file"
      monitor "screendump $file -f $format"
      until [ "$size_now" -gt 0 ] && [ "$size_now" = "$last" ]; do
        [ "$waited" -lt 100 ] || { echo "no screendump after 10 s" >&2; return 1; }
        sleep 0.1
        waited=$((waited + 1))
        last=$size_now
        size_now=$(stat -c %s "$file" 2>/dev/null || echo 0)
      done
    }

    # The firmware's text screen has its own size and the cleared screen is black: the splash is a frame of the asked size with
    # ink on it. A raw PPM starts with its size and holds only zeroes after the header while the screen is black.
    has_splash() {
      dump "$state/probe.ppm" ppm || return 1
      [ "$(head -c 32 "$state/probe.ppm" | sed -n 2p)" = "''${size%x*} ''${size#*x}" ] || return 1
      [ -n "$(tail -c +24 "$state/probe.ppm" | LC_ALL=C tr -d '\0' | head -c 1)" ]
    }

    shot() {
      dump "$out/$1.png" png
      echo "shot: $out/$1.png"
    }

    keys() {
      local key
      for key in "$@"; do
        monitor "sendkey $key"
        sleep 0.15
      done
    }

    waited=0
    until has_splash; do
      [ "$waited" -lt 120 ] || { echo "rekta-shell-boot-vm: no picture of $size after 120 s" >&2; exit 1; }
      sleep 1
      waited=$((waited + 1))
    done
    shot 01-boot

    # Neither the screen nor the serial console says when the passphrase is asked for: it comes a few seconds later.
    sleep "$settle"
    shot 02-passphrase-prompt

    if [ -n "$escape" ]; then
      keys esc
      sleep 2
      shot 02b-after-escape
    fi

    keys w r o n g ret
    sleep 6
    shot 03-wrong-passphrase

    keys r e k t a ret
    sleep 2
    shot 04-right-passphrase

    waited=0
    until grep -aq 'root@' "$out/serial.log"; do
      [ "$waited" -lt 180 ] || { echo "rekta-shell-boot-vm: no login shell after 180 s" >&2; exit 1; }
      sleep 1
      waited=$((waited + 1))
    done
    sleep 1
    shot 05-booted
    serial 'ls /sys/firmware/acpi/bgrt; cat /proc/cmdline; ls /dev/dri; journalctl -b --no-pager -u plymouth-start; cat /run/plymouth/debug.log; echo proof-done'
    waited=0
    until grep -aq '^proof-done' "$out/serial.log"; do
      [ "$waited" -lt 20 ] || break
      sleep 1
      waited=$((waited + 1))
    done
    monitor quit
  '';
}
