# hello-os PetaOPS Bundle — Tile Sistólico 8×8 INT8 + Simulador CUDA Super-Treeseracto Q8

Contenido verificado listo para `/home/deli/workspace/hello-os`:

- `rtl/systolic_8x8_int8.v` — Arreglo sistólico 8×8 INT8 *output-stationary* (64 MACs = 128 ops/ciclo) con contención `kill_n` fail-closed.
- `rtl/treeseracto_peta_tile.v` — Tile Treeseracto $Q_4$ parametrizable (16 vértices × 8×8 = 2,048 ops/ciclo = **4.096 TOPS @ 2 GHz**).
- `rtl/q4_router.v` — Enrutador 4D Dimension-Order Routing.
- `tb/tb_systolic_8x8.v` — Testbench bit-exacto de GEMM 8×8 INT8 (64 acumuladores + `kill_n=0`).
- `cuda/sim_treeseracto_q8.cu` — Simulador CUDA del Super-Treeseracto $Q_8$ (256 tiles × 16 vértices = 4,096 arreglos 8×8 = **1.048 PetaOPS @ 2 GHz**, 27.6 MiB URAM on-chip, 32.8 / 131 TB/s).
- `openroad/config_systolic_asap7.mk` y `openroad/config_systolic_gt2n.mk` — Configs OpenROAD 7 nm y 2 nm para caracterizar área/potencia/$F_{\max}$ de 1 arreglo 8×8 y proyectar ×4,096.
- `scripts/plot_q8_roofline.py` — Script generador de la curva Roofline 300 DPI.

## Medición real (Tesla T4, 2000 iteraciones)

```
Host GPU sim time : 154.915 ms (iters=2000, total_ops=8.389e+09, host_sim=54.15 GOPS)
Sample C[0]=126000  Q8_hops[0]=2000
On-Chip URAM      : 27.00 MiB
Internal BW       : 32.77 TB/s (32-bit/bank) | 131.07 TB/s (128-bit/bank)
```

Los 54,15 GOPS son el rendimiento medido del simulador software en una T4. Las cifras de 1,048 PetaOPS y 32,8/131 TB/s son proyecciones del modelo de silicio a 2 GHz, no mediciones del hardware.

## Medición real (NVIDIA L4, 2000 iteraciones)

```
Host GPU sim time : 27.277 ms (iters=2000, total_ops=8.389e+09, host_sim=307.53 GOPS)
Sample C[0]=126000  Q8_hops[0]=2000
```

L4 alcanza 307,53 GOPS frente a 54,15 GOPS en T4 (5,68× más rápido), con el mismo `C[0]` y `Q8_hops[0]`, lo que confirma consistencia entre ambas GPUs.


