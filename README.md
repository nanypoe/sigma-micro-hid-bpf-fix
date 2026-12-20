# sigma-micro-hid-bpf-fix

[Leer en Español](README.es.md)

Automatic and persistent **HID-BPF** fix for USB keyboards using **SiGma Micro** chips (`1c4f:0202` by default, configurable for any `VID:PID`) whose `Fn` / multimedia keys fail to work or freeze the keyboard on Linux due to a corrupted HID Report Descriptor (`error -22` / `unbalanced collection at end of report description` in `hid-generic`).

## The Problem (Explained Simply)

Many budget USB keyboards expose **two** HID interfaces under the same `VID:PID`:
1. **`input0` (Generic Desktop, `0x05 0x01`)**: The main typing keyboard.
2. **`input1` (Consumer Control, `0x05 0x0c`)**: Multimedia and `Fn` keys.

In affected SiGma Micro firmwares, the report descriptor for `input1` is malformed (`unbalanced collection`), causing `hid-generic` to reject it with error `-22`. When you press `Fn` or media keys, the device can stop responding or freeze.

This BPF program safely intercepts **only `input1`** by checking its header bytes (`0x05, 0x0c`)—never by `hctx->size`—and replaces its descriptor with a valid Consumer Control descriptor, leaving `input0` completely untouched.

## Tested Hardware & Known Brands

Tested and working on **CachyOS (Arch Linux)** (December 2026) with:
* **Brave KB6748BK** (`1c4f:0202`)

This same chip family is commonly rebranded in generic keyboard/mouse combos sold under names such as **Brave, Soul, Necnon, Genius, Tracer, Rapoo**, and others.

## Requirements

* Linux Kernel **6.3+** with BTF enabled (`/sys/kernel/btf/vmlinux`)
* `clang`, `bpftool`, `libbpf`, and `udev-hid-bpf` (the installer handles these on Arch and Debian/Ubuntu-based distros)

## Quick Installation

Run the installer (defaults to `1c4f:0202`):

```bash
chmod +x install.sh
./install.sh
```

### Custom VID:PID

Find your keyboard ID with `lsusb` and pass it as arguments:

```bash
./install.sh 1c4f 0202
```

Unplug and replug your keyboard after installation.

## Verification

Check that the BPF object is loaded and attached:

```bash
udev-hid-bpf list-loaded
```

Check kernel messages (there should be no `-22` or `unbalanced collection` error for `input1`):

```bash
dmesg | grep -i -E "hid|1c4f|sigma"
```

## Uninstallation

```bash
./install.sh --uninstall
```

## License

GPL-2.0-only (required for Linux kernel eBPF programs).
