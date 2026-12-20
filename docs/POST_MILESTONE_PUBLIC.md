# Hello OS v2/v3 & HK-1 — Escalamiento Físico 7 nm → 2 nm GAAFET+BSPDN y Benchmarks en Vivo Tesla T4 CUDA-Q

**Radhika Chain Research** · **Repositorio:** <https://github.com/deliciosoradha/hello-os> (Licencia: **BSL 1.1**, conversión a Apache-2.0 el 2030-12-18) · **Archivo Zenodo:** <https://zenodo.org> *(DOI asignado al publicar el depósito)*

---

## Resumen Ejecutivo (Spanish / English Summary)

Presentamos la publicación técnica unificada de **Hello OS v2/v3** y **HK-1**, integrando verificación RTL/firmware de extremo a extremo, cierre físico de silicio RTL-a-GDSII en OpenROAD sobre PDKs académicos predictivos de **7 nm FinFET (ASAP7)** y **2 nm GAAFET con Backside Power Delivery Network (GT2N)**, mapas físicos reproducidos en Google Colab y mediciones en vivo sobre **NVIDIA Tesla T4 (`sm_75`, CUDA 13.0)** con CUDA-Q 0.17.0, PyTorch HyperQ y Triton 3.8.0.

We release the unified hardware, physical-design, and hybrid quantum-classical evaluation of **Hello OS v2/v3** and **HK-1**, uniting deterministic bare-metal containment, predictive 7 nm-to-2 nm physical silicon closure, and live Tesla T4 CUDA-Q/Triton benchmarks under strict reproducibility and physical-scope boundaries.

---

## 1. Firmware Bare-Metal, RTL v2/v3 y Paridad Bit-Exacta

| Subsistema | Artefacto | Resultado Verificado |
|---|---|---|
| Kernel ARM Cortex-M4 v2 | `hello_os.bin` (baseline v2) | **596 bytes** `.text` (`0` `.data` / `0` `.bss`), trama heartbeat 16 B |
| Kernel ARM Cortex-M4 v3 | `kernel/kernel.c` → `artifacts/local/hello_os.bin` | **939 bytes** `.text` (`0` `.data` / `0` `.bss`), self-test URAM + comando UART `'G'` |
| `hello_soc` v2 (legacy) | `fpga/top_tb_legacy.v` (Icarus Verilog 12.0) | **19/19 checks PASS** (watchdog `0x4000_2000`, `kill_n` fail-closed) |
| `hello_soc` v3 (unificado) | `fpga/top_tb.v` (Icarus Verilog 12.0) | **21/21 checks PASS** (UART/GPIO/WDT + URAM 4-bank + GPU SIMD) |
| Treeseracto $Q_4$ 108 KiB | `uram/tb_treeseracto_108k.v` | **13/13 checks PASS** (16 vértices $Q_4$ × 64 slots Hilbert-8×8) |
| Arreglo Sistólico 8×8 INT8 | `tb/tb_systolic_8x8.v` | **65/65 checks PASS** (64 acumuladores + bloqueo `kill_n=0`) |
| `hk1_top` RTL & Paridad C | `hk1/tb/tb_hk1.v` & `hk1/jayah/verify_parity.c` | **6,667/6,667** checks RTL + **74,944/74,944** vectores bit-exactos (0 fallos) |
| Fast-Lane `GateReceipt` (x86_64) | `bench/results/runtime.json` | **6,223.4 receipts/s**, **100,000/100,000** iteraciones sin discrepancias |

---

## 2. Escalamiento Físico 7 nm FinFET (ASAP7) → 2 nm GAAFET+BSPDN (GT2N)

Todos los diseños listados completaron el flujo OpenROAD-flow-scripts hasta `6_final.gds` con **0 errores DRC** y **LEC PASS**.

### 2.1 `hello_soc` (Watchdog + AHB-Lite + UART/GPIO)

| Métrica Post-Route | ASAP7 (7 nm FinFET) | GT2N (2 nm GAAFET+BSPDN) | Cambio (2 nm vs 7 nm) |
|---|---:|---:|---:|
| Reloj objetivo (SDC) | 2,000 ps (500 MHz) | 500 ps (2.0 GHz) | 4.00× |
| $F_{\max}$ post-route | 1.0136 GHz | **3.0659 GHz** | **3.02×** |
| Setup WNS / TNS | +1,013.45 ps / 0.0 ps | +173.83 ps / 0.0 ps | Timing cerrado |
| Área de die ($\mu\text{m}^2$) | 400.04 | **169.07** | **2.37× menor** |
| Área lógica activa ($\mu\text{m}^2$) | 117.38 | **39.54** | **2.97× menor** |
| Longitud de alambre / Vías | 1,976 $\mu\text{m}$ / 7,156 | **1,208 $\mu\text{m}$ / 6,152** | **-38.9% WL** |
| Potencia / Energía por ciclo | 181.35 $\mu\text{W}$ / 0.363 pJ | 369.71 $\mu\text{W}$ / **0.185 pJ** | **-49.0% pJ/ciclo** |
| Fuga estática | 0.080 $\mu\text{W}$ | 26.08 $\mu\text{W}$ | Trade-off multi-$V_t$ |
| DRC / LEC | 0 / PASS | **0 / PASS** | Limpio |

### 2.2 `hk1_top` — Cierre de Timing Antes/Después (`mod108` CRT + `rfc_mac` LUT fusionada)

Mediante descomposición por Teorema Chino del Resto en `mod108.v` ($108 = 4 \times 27$, eliminando divisores de 32 bits) y fusión Stage-1 en `rfc_mac.v` ($m_{\text{pos},q11}(p) = 27 \cdot \text{recip}_{q15}(p)$), manteniendo sin cambios las restricciones SDC (`2,000 ps` ASAP7, `500 ps` GT2N, `clk_io_pct = 0.2`) y la paridad bit-exacta (74,944 vectores):

| Métrica `hk1_top` | ASAP7 Antes | ASAP7 Después | GT2N Antes | GT2N Después |
|---|---:|---:|---:|---:|
| Setup WNS (ps) | -383.14 | **+37.57** (+109.81%) | -505.92 | **-221.04** (+56.31%) |
| Setup TNS (ps) | -5,978.01 | **0.00** (+100.0%) | -6,783.86 | **-3,520.24** (+48.11%) |
| $F_{\max}$ post-route | 0.4196 GHz | **0.5096 GHz** (+21.44%) | 0.9941 GHz | **1.3869 GHz** (**2.72×** vs 7 nm) |
| Área de die ($\mu\text{m}^2$) | 1,221.71 | **959.02** (-21.50%) | 461.35 | **421.09** (**2.28×** menor que 7 nm) |
| Área lógica activa ($\mu\text{m}^2$) | 415.71 | **282.63** (-32.01%) | 163.55 | **144.44** (**1.96×** menor que 7 nm) |
| Potencia total ($\mu\text{W}$) | 679.43 | **408.21** (-39.92%) | 1,754.21 | **1,424.14** (-18.82%) |
| Energía / ciclo (pJ) | 1.359 | **0.816** (-39.92%) | 0.877 | **0.712** (-18.82%) |
| Alambre ($\mu\text{m}$) / Vías | 7,547 / 31,062 | 5,473 / 20,072 | 6,021 / 38,751 | 6,865 / 38,004 |
| Hold WNS / Hold Skew (ps) | 56.07 / 3.12 | 53.12 / 2.89 | 43.77 / 0.00 | 46.44 / 0.00 |
| DRC / LEC | 0 / PASS | **0 / PASS** | 0 / PASS | **0 / PASS** |

**Límite combinacional honesto en GT2N (`-221.04 ps`):** En 7 nm ASAP7, `hk1_top` cierra timing por completo (+37.57 ps WNS, 0 violaciones). En 2 nm GT2N (presupuesto combinacional de 300 ps tras 200 ps de retardo I/O), el camino crítico queda acotado por ~38 niveles lógicos ELVT en la cadena combinacional `8×20 -> 17×16` de `rfc_mac` (el cableado solo aporta ~3% del retardo); insertar registros de pipeline alteraría la paridad RTL combinacional ciclo-a-ciclo.

### 2.3 Verificación de Mapas Físicos en Google Colab (`artifacts/colab/colab_map_manifest.json`)

Los cuatro GDSII (`asap7/hello_soc`, `gt2n/hello_soc`, `asap7/hk1_top`, `gt2n/hk1_top`) fueron renderizados a escala exacta dentro de Google Colab (`gdstk 1.0.3` + `matplotlib 3.10.0`) produciendo `hello_os_7nm_vs_2nm_colab_map.png` (2,318,653 bytes) y `hello_os_meru_hilbert_colab_heatmap.png` (246,798 bytes), junto con renders de alta resolución individuales en `artifacts/{asap7,gt2n}/{hello_soc,hk1_top}/`.

---

## 3. Benchmarks en Vivo en Google Colab NVIDIA Tesla T4 (`sm_75`, CUDA 13.0)

Registro completo en `artifacts/colab/t4_cudaq_v3_benchmark.json` (Tesla T4 15,360 MiB, driver 580.82.07, CUDA 13.0, Python 3.13.18):

- **CUDA-Q 0.17.0 (`--target nvidia`, `LIVE_CUDAQ`):** Bell 2q (`00: 989, 11: 1011`, 2,000/2,000 paridad par); escalamiento GHZ 4q–16q en `0.889 ms` (4q), `3.640 ms` (8q), `4.416 ms` (12q), `2.731 ms` (14q) y `3.046 ms` (16q) con 2,000/2,000 paridad par; retícula Hilbert-2D 16q en `3.296 ms` (1,530 bitstrings únicos).
- **PyTorch 2.14.1+cu130 HyperQ (`LIVE_PYTORCH_CUDA_HYPERQ`):** 256 trayectorias Kraus ruidosas a `4,211.33 traj/s` (12q, 88.63 MB), `2,400.37 traj/s` (14q, 221.08 MB) y `529.79 traj/s` (16q, 751.07 MB) con `max_norm_error = 1.2e-7`. En lotes pequeños de 256 trayectorias, el overhead de despacho multi-stream arroja `hyperq_speedup` de `0.438×` (12q), `1.001×` (14q) y `0.978×` (16q) frente a un solo stream que ya satura las SMs de la T4.
- **Triton 3.8.0 (`LIVE_TRITON_GPU`):** Kernel fusionado `Ry + k0` a **14.544 G-amplitudes/s** (`0.5768 ms`); coalescing de memoria 2D Hilbert-2D vs Row-Major con **1.2155×** de aceleración en `2048×2048` (`182.42` vs `150.08 GB/s`) y **1.3373×** en `4096×4096` (`96.66` vs `72.28 GB/s`), con `bit_exact_parity = true`.
- **CUDA nativo (`sm_75`):** `hello_ashta_kernel` PASS; `sim_treeseracto_q8` PASS en `145.076 ms` (**57.82 GOPS** de simulación en host GPU sobre 256 tiles × 16 vértices × 8×8 INT8; la cifra de 1.048576 PetaOPS es proyección de silicio a 2.0 GHz); `sim_hello_l4` PASS en `WDT+16B` (**66.82 G-checks/s**, 0 errores) y `Hilbert-8` (0 violaciones Manhattan), reportando con transparencia que el sub-check heredado `mod108` de `cuda/sim_hello_l4.cu` falla por la constante recíproca errónea `0x25ED097B` ($2^{38}/432$ en lugar de $2^{38}/108$, distinta del RTL/C bit-exacto).
- **Suites de pruebas:** `t4_pytest` **13/13** en Tesla T4; `pytest` local **18/18** base más pruebas de regresión post-cierre.

---

## 4. Límites Físicos, Arquitectónicos y de Alcance (Declaración Honesta)

1. **PDKs predictivos académicos vs. silicio fabricado:** ASAP7 (7 nm) y GT2N (2 nm) validan síntesis, enrutado, DRC/LEC y tendencias de escalamiento PPA bajo modelos académicos; **no** son máscaras de fundición comerciales. El tape-out físico apunta a shuttles abiertos (SkyWater 130 nm / Tiny Tapeout).
2. **Materiales y fotónica fuera de CMOS:** Los conceptos de canales grafeno/MoS₂ o bus óptico plasmónico siguen acotados por fuga de banda cero en grafeno, pérdida óhmica en guías plasmónicas y ausencia de PDKs abiertos de fundición; no se presentan mediciones fabricadas para esos módulos.
3. **Muros exponenciales $2^n$ y $4^n$ en simulación cuántica:** Ninguna indexación Hilbert-2D o compresión Meru-Pingala evade la escala $O(2^n)$ del statevector ni $O(4^n)$ de matrices densidad en circuitos genéricos con entrelazamiento de ley de volumen. En Tesla T4 (13.6 GiB útiles), el límite físico exacto es **30 qubits** (`complex64`) y **15 qubits** en matriz densidad (`complex64`). La compresión combinádica Meru-Pingala es exacta únicamente para hamiltonianos que conservan excitaciones, y los regímenes MPS/Clifford aplican solo dentro de sus dominios matemáticos.
