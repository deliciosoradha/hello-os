# hello-os v3 Drop-In: Integración GPU Unified-RAM (URAM) en `/home/deli/workspace/hello-os`

Paquete drop-in listo para copiar sobre `/home/deli/workspace/hello-os` sin colisiones en el mapa MMIO v2.

## Qué actualiza / añade
- `fpga/ahb_lite_bridge.v` — Puente AHB-Lite ampliado de 8 a **32 bits** con soporte de wait states (`bus_ready`).
- `fpga/hello_soc.v` — SoC v3 unificado: mantiene `0x0000..0x2004` intactos e integra `hello_uram_tile` en `0x3000..0x33FC` (URAM 4 bancos zero-copy + Hilbert-2D) y `0x4000..0x400C` (registros GPU) acoplado al mismo `kill_n` del watchdog.
- `uram/` — `hello_uram_tile.v`, `uram_banked_sram.v`, `gpu_simd_core.v`, `hilbert_swizzle.v`.
- `kernel/kernel.c` — Kernel freestanding Cortex-M4 v3 con self-test zero-copy en URAM (`URAM[64] == 200`), comando UART `'G'` y telemetría `gpu_acc`/`gpu_cycles` + flag `gpu_ok` en el heartbeat de 16 bytes.
- `fpga/top_tb.v` — Testbench AHB-Lite 32-bit completo (GPIO, WDT, URAM lineal + Hilbert-2D, GPU zero-copy y bloqueo por `kill_n=0`).
- `Makefile` + `asap7/config_uram_soc.mk` — Target `make uram` + configuración OpenROAD ASAP7 para el SoC completo.

## Instalación en tu workspace
```bash
unzip -o hello_os_uram_dropin.zip -d /home/deli/workspace/hello-os
cd /home/deli/workspace/hello-os
make fpga kernel
```
