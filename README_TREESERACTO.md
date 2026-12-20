# URAM Treeseracto 108 KiB (1008 símbolos + 16 raíces Q4)

Extensión de memoria unificada BRAM para `/home/deli/workspace/hello-os`:

- `uram/uram_treeseracto_108k.v`: 16 bancos BRAM independientes (`(* ram_style = "block" *)`, 1 por vértice del teseracto 4D $Q_4$) × 64 slots × 27 palabras de 32 bits = **110,592 bytes (108 KiB exactos)**, con 1008 símbolos activos + 16 slots raíz (slot 0 por vértice). Generador de direcciones 0-DSP `(slot << 5) - (slot << 2) - slot + word`.
- `uram/hilbert_8x8.v`: Biyección Hilbert-2D orden 3 (`8×8 = 64` slots por vértice) con raíz invariante `(0,0) -> 0`.
- `uram/q4_router.v`: Enrutador 4D Dimension-Order Routing (DOR, libre de deadlock, diámetro máximo 4 saltos).
- `fpga/ahb_lite_bridge_108k.v`: Puente AHB-Lite 32-bit con ventana de 256 KiB (`0x4002_0000..0x4003_AFFF` para los 108 KiB zero-copy).
- `uram/tb_treeseracto_108k.v`: Testbench completo verificado en `iverilog -g2005 -Wall` + `vvp`.

## Simulación rápida
```bash
iverilog -g2005 -Wall -o sim_ts.vvp uram/hilbert_8x8.v uram/q4_router.v uram/uram_treeseracto_108k.v uram/tb_treeseracto_108k.v
vvp sim_ts.vvp
```
