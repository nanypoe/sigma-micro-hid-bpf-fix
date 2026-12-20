# sigma-micro-hid-bpf-fix

[Read in English](README.md)

Reparación automática y persistente mediante **HID-BPF** para teclados USB con chip **SiGma Micro** (`1c4f:0202` por defecto, configurable para cualquier `VID:PID`) cuyas teclas `Fn` / multimedia no funcionan o congelan el teclado en Linux debido a un HID Report Descriptor corrupto (`error -22` / `unbalanced collection at end of report description` en `hid-generic`).

## El problema (explicación sencilla)

Muchos teclados USB económicos exponen **dos** interfaces HID bajo el mismo `VID:PID`:
1. **`input0` (Generic Desktop, `0x05 0x01`)**: El teclado principal para escribir.
2. **`input1` (Consumer Control, `0x05 0x0c`)**: Las teclas multimedia y combinaciones `Fn`.

En estos chips SiGma Micro, el descriptor de `input1` viene corrupto (`unbalanced collection`), provocando que `hid-generic` lo rechace con error `-22`.

Este programa eBPF intercepta **únicamente `input1`** comprobando sus bytes de cabecera (`0x05, 0x0c`) —nunca usando `hctx->size`— y reemplaza su descriptor por uno válido de Consumer Control, dejando `input0` intacto para no congelar el teclado.

## Hardware probado y marcas conocidas

Probado y funcionando en **CachyOS (Arch Linux)** (diciembre de 2026) con:
* **Brave KB6748BK** (`1c4f:0202`)

Este mismo chip es habitual en combos genéricos vendidos bajo marcas como **Brave, Soul, Necnon, Genius, Tracer, Rapoo**, entre otras.

## Requisitos

* Kernel Linux **6.3+** con soporte BTF (`/sys/kernel/btf/vmlinux`)
* `clang`, `bpftool`, `libbpf` y `udev-hid-bpf` (el script los instala automáticamente en distros basadas en Arch o Debian/Ubuntu)

## Instalación rápida

Ejecuta el instalador (por defecto usa `1c4f:0202`):

```bash
chmod +x install.sh
./install.sh
```

### Usar otro VID:PID

Obtén el ID de tu teclado con `lsusb` y pásalo como argumento:

```bash
./install.sh 1c4f 0202
```

Desconecta y vuelve a conectar el teclado al finalizar.

## Verificación

Comprueba que el programa eBPF está cargado:

```bash
udev-hid-bpf list-loaded
```

Revisa los logs del kernel:

```bash
dmesg | grep -i -E "hid|1c4f|sigma"
```

## Desinstalación

```bash
./install.sh --uninstall
```

## Licencia

GPL-2.0-only (obligatoria para programas eBPF del kernel Linux).
