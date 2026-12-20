# hello-os (Unified v2 + v3 · HK-1 · URAM/Treeseracto · ASAP7 7 nm & GT2N 2 nm · CUDA-Q T4)

Workspace unificado en `/home/deli/workspace/hello-os` (enlace simbólico `/home/deli/hello-os`) bajo **Business Source License 1.1 (BSL 1.1)** (`LICENSE`, conversión a Apache-2.0 el 2030-12-18).

Documentación complementaria del workspace:
- `README_DROPIN.md` — Integración `hello_soc` v3 con URAM zero-copy (`0x3000..0x33FC`, `0x4000..0x400C`)
- `README_TREESERACTO.md` — Tejido BRAM Treeseracto $Q_4$ de 108 KiB (`0x4002_0000..0x4003_AFFF`)
- `README_PETA_Q8.md` — Arreglo sistólico 8×8 INT8 (`rtl/`) y simulador CUDA Super-Treeseracto $Q_8$
- `docs/POST_MILESTONE_PUBLIC.md` — Resumen técnico público bilingüe con resultados y límites físicos
- `docs/papers/hello_os_v2_asap7_gt2n_silicon_paper.pdf` — Paper 7 nm → 2 nm GAAFET+BSPDN y CUDA-Q / Meru-Hilbert T4
- `docs/papers/radhika_deterministic_fastlane_paper.pdf` — Paper fast-lane determinista zero-LLM (ARM + HK-1 + x402/MPP)

## Estructura

```text
hello-os/
  Makefile                       # make all | fpga | uram | treeseracto | peta | hk1 | kernel | test | audit
  fpga/                          # hello_soc.v v3 + ahb_lite_bridge_108k.v + uart_{tx,rx}.v + top_tb.v + top_tb_legacy.v
  uram/                          # hello_uram_tile.v, uram_banked_sram.v, gpu_simd_core.v, uram_treeseracto_108k.v, q4_router.v
  rtl/ tb/                       # systolic_8x8_int8.v, treeseracto_peta_tile.v, q4_router.v, tb_systolic_8x8.v
  hk1/                           # HK-1 RTL (mod108 CRT, hilbert2d, rfc_mac fused LUT, hk1_top) + C core + paridad (74,944 vec)
  kernel/                        # ARM Cortex-M4 freestanding v3 (939 B .text; v2 baseline 596 B) + heartbeat 16B
  asap7/ gt2n/ openroad/         # Configs OpenROAD 7 nm FinFET (ASAP7) y 2 nm GAAFET+BSPDN (GT2N)
  cuda/                          # sim_hello_l4.cu, sim_treeseracto_q8.cu, hello_ashta_kernel.cu
  cudaq/                         # meru_hilbert_quantum.py, hello_cudaq_kernel.py, test_meru_hilbert_quantum.py
  scripts/                       # leak_audit.py, render_colab_maps.py, render_gds_preview.py, test_scripts.py, Colab runners
  bench/                         # resultados Jayah (efficiency.json/md, runtime.json: 6,223.4 receipts/s)
  docs/                          # papers (.tex/.pdf), POST_MILESTONE_PUBLIC.md, specs hardware y maquiladora
  artifacts/
    local/                       # binarios ELF/BIN/HEX, logs RTL, hk1_timing_closure_comparison.json
    asap7/ gt2n/                 # 6_final.gds, 6_report.json, 5_2_route.json y renders PNG (hello_soc + hk1_top)
    colab/                       # colab_map_manifest.json, mapas 2x2/heatmap, t4_cudaq_v3_benchmark.json
```

## Mapa de memoria unificado (`hello_soc` v2/v3 ↔ `kernel/kernel.c`)

| Dirección AHB-Lite | Registro / Ventana | Acceso | Descripción |
|---|---|---|---|
| `0x4000_0000` | `UART_TXDATA` | W | Byte TX 8N1 |
| `0x4000_0004` | `UART_STATUS` | R | `tx_busy`, `rx_valid`, `wdt_fault`, `gpu_busy`, `gpu_done` |
| `0x4000_0008` | `UART_RXDATA` | R | Byte RX (limpia `rx_valid`) |
| `0x4000_1000` | `GPIO_OUT` | R/W | `bit0=alive`, `bit1=ok`, `bit2=kill` |
| `0x4000_2000` | `WDT_CTRL` | W | `0x5A`=armar, `0xA5`=kick, `0xFF`=contención fail-closed |
| `0x4000_2004` | `WDT_STATUS` | R | `bit0=armed`, `bit1=fault_latched` (`kill_n = ~wdt_fault`) |
| `0x4000_3000..33FC` | `URAM_TILE` | R/W | v3 URAM 4 bancos zero-copy + Hilbert-2D (256 × 32-bit) |
| `0x4000_4000..400C` | `GPU_SIMD` | R/W | `GPU_CTRL/CFG/ACC/CYCLES` acoplados a `kill_n` |
| `0x4002_0000..3AFFF` | `TREESERACTO` | R/W | v3 108 KiB BRAM (16 vértices $Q_4$ × 64 slots Hilbert-8×8 × 27 words) |

## Métricas Verificadas

- **RTL y Firmware:** `hello_soc` v2 **19/19** (`top_tb_legacy.v`), `hello_soc` v3 **21/21** (`top_tb.v`), Treeseracto 108 KiB **13/13**, Sistólico 8×8 INT8 **65/65**, `hk1_top` **6,667/6,667** RTL + **74,944/74,944** paridad C↔RTL; ARM Cortex-M4 **596 B** (v2) / **939 B** (v3); `GateReceipt` x86_64 **6,223.4 receipts/s** (100,000/100,000).
- **Silicio Predictivo OpenROAD (DRC=0, LEC=PASS):**
  - `hello_soc`: 7 nm ASAP7 `1.014 GHz`, `400.04 um^2`, `0.363 pJ/cyc` → 2 nm GT2N **`3.066 GHz` (3.02×)**, **`169.07 um^2` (2.37× menor)**, **`0.185 pJ/cyc` (-49.0%)**.
  - `hk1_top` (cierre de timing CRT + LUT fusionada): 7 nm ASAP7 **`+37.57 ps` WNS**, `0.0 ps` TNS, **`0.5096 GHz`**, `959.02 um^2`, `408.21 uW` → 2 nm GT2N **`1.3869 GHz` (2.72×)**, **`421.09 um^2` (2.28× menor)**, `-221.04 ps` WNS (+56.31% vs `-505.92 ps`, acotado por ~38 niveles ELVT combinacionales en `rfc_mac`).
- **Google Colab Tesla T4 (`sm_75`, CUDA 13.0, `t4_cudaq_v3_benchmark.json`):** CUDA-Q 0.17.0 (`LIVE_CUDAQ` 4q–16q GHZ `0.889–3.046 ms` + 16q Hilbert-2D `3.296 ms`), Triton 3.8.0 (`14.544 G-amp/s` y **1.2155× / 1.3373×** coalescing Hilbert-2D vs Row-Major), PyTorch 2.14.1+cu130 HyperQ (`4,211 / 2,400 / 530 traj/s` a 12q/14q/16q), `sim_treeseracto_q8` (`57.82 GOPS` host sim), `WDT+16B` (`66.82 G-checks/s`), `t4_pytest` **13/13 PASS**.

## Reproducción rápida

```bash
# Verificación local completa (RTL v2/v3 + URAM + Sistólico + HK-1 + ARM Cortex-M4 + pytest + leak_audit)
make all

# Suite de pruebas Python sin caché
pytest -p no:cacheprovider -q cudaq/test_meru_hilbert_quantum.py scripts/test_scripts.py

# Auditoría de seguridad (0 fugas)
python3 scripts/leak_audit.py

# Compilación CUDA T4/L4 (ajustar NVCC_ARCH=sm_75 o sm_89)
make cuda cuda-q8 NVCC_ARCH=sm_75
```
