# sigma-micro-hid-bpf-fix
Automatic and persistent **HID-BPF** fix for USB keyboards using **SiGma Micro** chips (`1c4f:0202` by default, configurable for any `VID:PID`) whose `Fn` / multimedia keys fail to work or freeze the keyboard on Linux due to a corrupted HID Report Descriptor (`error -22` / `unbalanced collection at end of report description` in `hid-generic`).
