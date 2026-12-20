// SPDX-License-Identifier: GPL-2.0-only
/*
 * HID-BPF fixup for SiGma Micro USB keyboards (default 1c4f:0202)
 * Fixes corrupted Consumer Control HID report descriptor (-22 / unbalanced collection)
 * without touching the primary keyboard interface (input0).
 */

#include "vmlinux.h"
#include <bpf/bpf_helpers.h>
#include <bpf/bpf_tracing.h>

/*
 * udev-hid-bpf reads bus, vid, and pid from BTF array lengths (nr_elems)
 * inside _device_ids in the .hid_bpf_config section.
 */
const union {
    struct {
        const char (*name)[0];
        const char (*bus)[0x0003];   /* BUS_USB */
        const char (*group)[0x0001]; /* Group 1 */
        const char (*vid)[0x1c4f];   /* Vendor ID */
        const char (*pid)[0x0202];   /* Product ID */
    } _entry0;
} _device_ids SEC(".hid_bpf_config") = {};

/* Valid Consumer Control HID Report Descriptor */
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

    /*
     * Filter strictly by header bytes, NEVER by hctx->size:
     *   - input0 (0x05, 0x01): Generic Desktop (main keyboard) -> DO NOT TOUCH
     *   - input1 (0x05, 0x0c): Consumer Control (Fn/media keys) -> FIX
     */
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
