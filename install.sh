#!/usr/bin/env bash
set -euo pipefail

# Defaults for SiGma Micro (e.g., Brave KB6748BK)
DEFAULT_VID="1c4f"
DEFAULT_PID="0202"
PREFIX="0010-SigmaMicro__"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    echo "Usage:"
    echo "  $0 [VID] [PID]       Build and install the HID-BPF fix (default: ${DEFAULT_VID} ${DEFAULT_PID})"
    echo "  $0 --uninstall       Remove installed BPF object, udev rules, and reload udev"
    echo "  $0 --help            Show this help message"
}

check_btf() {
    if [[ ! -f /sys/kernel/btf/vmlinux ]]; then
        echo "[ERROR] /sys/kernel/btf/vmlinux not found."
        echo "Your kernel must be compiled with CONFIG_DEBUG_INFO_BTF=y (Linux 6.3+ recommended)."
        exit 1
    fi
}

install_deps() {
    echo "[INFO] Checking and installing dependencies..."
    if command -v pacman >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm clang bpf libbpf udev-hid-bpf || {
            echo "[WARN] Could not install all packages via pacman. If udev-hid-bpf is in the AUR, install it with yay/paru."
        }
    elif command -v apt-get >/dev/null 2>&1; then
        sudo apt-get update
        sudo apt-get install -y clang bpftool libbpf-dev udev-hid-bpf || {
            echo "[WARN] Ensure udev-hid-bpf and bpftool are available for your Debian/Ubuntu release."
        }
    else
        echo "[WARN] Unsupported package manager. Please install manually: clang, bpftool, libbpf, udev-hid-bpf."
    fi
}

uninstall_fix() {
    local vid="${1:-$DEFAULT_VID}"
    local pid="${2:-$DEFAULT_PID}"
    local base_name="${PREFIX}${vid}-${pid}"

    echo "[INFO] Uninstalling ${base_name}..."
    sudo rm -f "/etc/udev-hid-bpf/${base_name}.bpf.o"
    sudo rm -f "/usr/lib/firmware/hid/bpf/${base_name}.bpf.o"
    sudo rm -f "/etc/udev/rules.d/"*"${vid}"*"${pid}"*".rules"
    sudo rm -f "/etc/udev/rules.d/81-hid-bpf-${base_name}.rules"

    echo "[INFO] Reloading udev rules..."
    sudo udevadm control --reload-rules
    sudo udevadm trigger

    echo "[DONE] Uninstallation complete. Unplug and replug your keyboard if needed."
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    usage
    exit 0
fi

if [[ "${1:-}" == "--uninstall" ]]; then
    uninstall_fix "${2:-$DEFAULT_VID}" "${3:-$DEFAULT_PID}"
    exit 0
fi

VID="${1:-$DEFAULT_VID}"
PID="${2:-$DEFAULT_PID}"

# Normalize to lowercase 4-hex-digit format
VID="$(echo "$VID" | tr '[:upper:]' '[:lower:]')"
PID="$(echo "$PID" | tr '[:upper:]' '[:lower:]')"

if [[ ! "$VID" =~ ^[0-9a-f]{4}$ || ! "$PID" =~ ^[0-9a-f]{4}$ ]]; then
    echo "[ERROR] Invalid VID:PID format. Use 4 hex digits each (e.g., 1c4f 0202)."
    exit 1
fi

BASE_NAME="${PREFIX}${VID}-${PID}"
SRC_FILE="${SCRIPT_DIR}/${BASE_NAME}.bpf.c"
OBJ_FILE="${SCRIPT_DIR}/${BASE_NAME}.bpf.o"
VMLINUX_H="${SCRIPT_DIR}/vmlinux.h"

check_btf
install_deps

echo "[INFO] Generating vmlinux.h from /sys/kernel/btf/vmlinux..."
bpftool btf dump file /sys/kernel/btf/vmlinux format c > "$VMLINUX_H"

echo "[INFO] Generating BPF source for ${VID}:${PID} -> ${SRC_FILE}"
cat > "$SRC_FILE" <<EOF
// SPDX-License-Identifier: GPL-2.0-only
#include "vmlinux.h"
#include <bpf/bpf_helpers.h>
#include <bpf/bpf_tracing.h>

const union {
    struct {
        const char (*name)[0];
        const char (*bus)[0x0003];
        const char (*group)[0x0001];
        const char (*vid)[0x${VID}];
        const char (*pid)[0x${PID}];
    } _entry0;
} _device_ids SEC(".hid_bpf_config") = {};

static const __u8 fixed_rdesc[] = {
    0x05, 0x0c,        /* Usage Page (Consumer) */
    0x09, 0x01,        /* Usage (Consumer Control) */
    0xa1, 0x01,        /* Collection (Application) */
    0x85, 0x01,        /*   Report ID (1) */
    0x19, 0x00,        /*   Usage Minimum (0) */
    0x2a, 0x80, 0x03,  /*   Usage Maximum (0x0380) */
    0x15, 0x00,        /*   Logical Minimum (0) */
    0x26, 0x80, 0x03,  /*   Logical Maximum (0x0380) */
    0x75, 0x10,        /*   Report Size (16) */
    0x95, 0x01,        /*   Report Count (1) */
    0x81, 0x00,        /*   Input (Data, Array, Abs) */
    0xc0               /* End Collection */
};

SEC("struct_ops/hid_rdesc_fixup")
int BPF_PROG(hid_fix_rdesc, struct hid_bpf_ctx *hctx)
{
    __u8 *data = hid_bpf_get_data(hctx, 0, 256);

    if (!data)
        return 0;

    if (data[0] == 0x05 && data[1] == 0x0c) {
        __builtin_memcpy(data, fixed_rdesc, sizeof(fixed_rdesc));
        return sizeof(fixed_rdesc);
    }

    return 0;
}

SEC(".struct_ops.link")
struct hid_bpf_ops sigma_micro_ops = {
    .hid_rdesc_fixup = (void *)hid_fix_rdesc,
};

char _license[] SEC("license") = "GPL";
EOF

echo "[INFO] Compiling ${OBJ_FILE}..."
clang -O2 -g -target bpf -D__TARGET_ARCH_x86 -I"$SCRIPT_DIR" -c "$SRC_FILE" -o "$OBJ_FILE"

echo "[INFO] Inspecting BTF metadata with udev-hid-bpf..."
INSPECT_OUT="$(udev-hid-bpf inspect "$OBJ_FILE" || true)"
echo "$INSPECT_OUT"

if ! echo "$INSPECT_OUT" | grep -qi "$VID" || ! echo "$INSPECT_OUT" | grep -qi "$PID"; then
    echo "[ERROR] udev-hid-bpf inspect did not detect ${VID}:${PID} in 'devices'."
    echo "Aborting installation to avoid installing an invalid BPF object."
    exit 1
fi

echo "[INFO] Installing BPF object with udev-hid-bpf..."
sudo udev-hid-bpf install --force "$OBJ_FILE"

echo "[INFO] Reloading udev rules..."
sudo udevadm control --reload-rules
sudo udevadm trigger

echo "[DONE] Installation successful! Unplug and reconnect your keyboard to apply the fix."
