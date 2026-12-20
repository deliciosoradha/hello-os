# Hello OS — Especificación de hardware por módulo y plan de silicio real
**ID:** RADHIKA-HW-2026-001 · **Fecha:** 2026-11-03 · **Autor:** Radhika Chain · **Versión:** 1.1
**Estado global:** RTL simulado (PASS funcional) · hardening y silicio NOT_RUN · **Alcance:** separar IP publicable de silicio fabricable

---

## 1. Propósito

La spec canónica de Hello OS describe un ASIC heterogéneo de 28 nm con canales de grafeno/MoS₂ y bus fotónico-plasmónico. **Ese tape-out no es fabricable con el acceso actual del proyecto**: no hay PDK de grafeno, no hay MPW abierto en 28 nm, y las fundiciones que ofrecen fotónica integrada no aceptan diseños sin acuerdo previo y NDA.

Este documento hace tres cosas:

1. Clasifica cada módulo por **nivel de madurez real** (no por lo que dice la spec).
2. Define **HK-1**, un test-chip digital fabricable en SkyWater 130 nm vía Tiny Tapeout, que pone en silicio las primitivas que sí existen en el código desplegado.
3. Separa el **paquete de IP** (paper/patente) del **paquete de silicio** (GDS, netlist, test), para no reclamar en un paper algo que no se fabricó.

---

## 2. Matriz de verdad por módulo

| Módulo (spec) | Claim de la spec | Evidencia local | Estado real | ¿Fabricable en este ciclo? |
|---|---|---|---|---|
| Resonant Fractal Compression | "Completado", 150:1 en 50 KB, <500 ms | Sin benchmark reproducible en este host; el zip HelloOS es un stub de ~1.500 LOC | **CLAIMED-UNVERIFIED** | No aplica (software) |
| Plasmonic Optical Bus | "En revisión", 1.2 TB/s, <0.5 pJ/bit | `PlasmonicBus.hpp` = 46 líneas de simulación, sin FDTD ni GDS | **CONCEPT** | **NO** — sin PDK fotónico accesible |
| Hilbert Space Memory | "Borrador", fragmentación 0.01% | `HilbertCurve.hpp` 2D marcado "placeholder"; algoritmo real y probado | **PARTIAL** (algoritmo sí, implementación 2D) | Sí, la primitiva 2D (HK-1) |
| Graphene/MoS₂ Transistor | "Diseñado", retención >10⁶ ciclos | `GrapheneTransistor.hpp` = 73 líneas, modelo Fowler-Nordheim, sin SPICE | **CONCEPT** | **NO** — material lab-scale, sin PDK |
| Prastara Risk Engine | "En pruebas", <0.5 ms/tx | Sin artefacto local verificable | **NOT_RUN** | No aplica (software) |
| Proof of Karma | "Borrador", <1.2 s, >15k TPS | Implementado en C++ (`karma_engine.cpp`); gate real = `nNonce % 108 == 0` + `KarmaHash ≤ target`; **commitment CERO** (G5 pendiente) | **IMPLEMENTED, PARTIAL** | Sí, el gate de nonce (HK-1) |
| CUDA-Q Backend | "Completado", 30 qubits en RTX 3060 | Sin GPU local; sesiones Colab creadas, benchmark no corrido | **NOT_RUN** | No aplica (GPU) |
| x402 Microtransactions | "Desplegado", >50k req/s | Gate :8116 y facilitator :8119 responden 402+challenge (vivo) | **PARTIAL** (vivo, sin benchmark de carga) | No aplica (software) |
| Radhika Chain State Sync | "En desarrollo", payload <10 MB | Nodo en reindex; cadena servible local hasta 218.078 bloques | **PARTIAL** | No aplica (software) |

**Regla de lectura:** "Diseñado" en la spec no significa layout, ni netlist, ni silicio. Solo HK-1 tiene un camino real a GDS en este ciclo.

---

## 3. Qué sí se puede fabricar en este ciclo

### 3.1 Vía principal: Tiny Tapeout (SkyWater 130 nm)

Datos verificados en `tinytapeout.com/faq` y portada (2026-11-02):

| Parámetro | Valor real |
|---|---|
| PDK | SkyWater 130 nm open PDK (`sky130A`); también shuttles IHP SG13G2 y GF180 |
| Área por tile | ≈160 × 100 µm (≈16.000 µm²), ~1.000 compuertas digitales |
| Pines | 8 entradas, 8 salidas, 8 bidireccionales + `clk` + `rst_n` |
| Reloj | ≥50 MHz (medido en silicio de test) |
| Fabricación | 6–9 meses + PCBA/fulfillment: hasta ~1 año |
| Entrega | 1 chip + devkit (demo board + breakout) |
| Shuttles abiertos | SKY26d y GF26c, cierre en ~44 días desde 2026-11-02 (≈2026-12-16) |
| Precio | Solo por calculadora oficial (`app.tinytapeout.com/calculator`); **no fijar cifra sin cotizar** |

### 3.2 Vía de prototipado previo: FPGA

Antes de tape-out, la misma lógica se valida en FPGA con toolchain abierto (Yosys/nextpnr). **Bloqueo actual:** no hay FPGA en el host; requiere compra o acceso remoto. Estado: **BLOCKED**.

### 3.3 Lo que NO tiene camino en este ciclo

- **Grafeno/MoS₂:** no existe PDK de fundición abierto; el crecimiento CVD y la litografía e-beam son acceso de laboratorio. TRL 2–3.
- **Fotónica integrada:** los PDK abiertos de fotónica (p. ej. SiEPIC EBeam) existen para layout e-beam académico, pero no hay shuttle gratuito ni acceso a fundición desde este proyecto. TRL 3–4.
- **28 nm:** ningún MPW abierto; los shuttles educativos son 130/180 nm.

---

## 4. HK-1 — Test-chip "Karma Gate" (SkyWater 130 nm)

### 4.1 Objetivo

Poner en silicio real **tres primitivas que ya existen en el stack RadhikaChain**, no maquetas especulativas:

1. **Gate de nonce PoK:** `nNonce % 108 == 0`, el gate que filtra cabeceras en la implementación actual (verificado en `pow.cpp`).
2. **Acumulador armónico RFC:** MAC en punto fijo Q1.15 que evaluúa `F(c,p) = (unicode(c) × 432 / (p+1)) × φ^-depth`.
3. **Índice de Hilbert 2D:** `(x,y) → índice` con el algoritmo estándar de intercalado de bits.

### 4.2 Diagrama de bloques (rev 1 — interfaz paralela, sin UART)

```
        ui_in[7:0] (data)                uo_out[7:0]  = result[7:0]
            │                                  ▲
            ▼                                  │
     ┌─────────────┐    ┌──────────────┐    ┌─────────────┐
     │  PIN LATCH  │───▶│  CMD DECODER │───▶│  RESULT MUX │
     │  8 bits     │    │  + REG FILE  │    └─────────────┘
     └─────────────┘    └──────┬───────┘           ▲
                               │                   │
              ┌────────────────┼───────────────────┤
              ▼                ▼                   ▼
     ┌────────────────┐ ┌──────────────┐ ┌──────────────────┐
     │  MOD-108 GATE  │ │ RFC HARMONIC │ │  HILBERT 2D MAP  │
     │  nNonce % 108  │ │ MAC Q1.15    │ │  order 4 (rev1)  │
     │  == 0 ?        │ │ φ^-1 = 0.618 │ │  order 8 (sim)   │
     └────────────────┘ └──────────────┘ └──────────────────┘
              │                │                   │
              └────────────────┴───────────────────┘
                               ▼
                    uio_out[7:0] = result[15:8]
                    uio_oe       = 8'hFF
```

### 4.3 Mapa de comandos (nivel, sin strobe)

`uio_in[2:0]` = cmd · `uio_in[7:3]` = arg · `ui_in` = data · resultado = `{uio_out, uo_out}`

| Cmd | Nombre | arg / data | Resultado |
|---|---|---|---|
| `1` | `LOAD_NONCE` | arg[1:0] = índice de byte, data = byte | — |
| `2` | `CHECK_NONCE` | — | bit 0 = `nNonce % 108 == 0` |
| `3` | `RFC_STEP` | arg[3:0] = `p`, data = `char` | 16 bits Q1.15 (saturado) |
| `4` | `HILBERT` | arg[3:0] = `x`, data[3:0] = `y` | índice de 8 bits (orden 4) |
| `5` | `STATUS` | — | `{8'h00, versión[3:0], 3'b000, pok_pass}` |
| `6` | `SET_DEPTH` | arg[3:0] = `depth` | — |

### 4.4 Presupuesto de área rev 1 (estimación, **NO medida**)

La rev 1 elimina el UART: son ~350 celdas menos y evita un divisor de baudios que no aporta nada al objetivo del chip. La interfaz es paralela por pines.

| Bloque | Estimación | Nota |
|---|---|---|
| Pin latch + decoder + reg file | ~180 celdas | nonce 32 b, depth 4 b, byte_idx 2 b |
| MOD-108 (32 bits) | ~250 celdas | `% 108` con constante → multiply-shift, sin divisor |
| MAC Q1.15 (2 multiplicadores) | ~600 celdas | 32×16 y 32×16, LUT de recíprocos y de φ^-d |
| Hilbert 2D orden 4 | ~120 celdas | 4 bits por eje, índice de 8 bits |
| Result mux + status | ~80 celdas | — |
| **Total** | **~1.230 celdas** | objetivo: 2 tiles (≈32.000 µm²) |

**Estado:** `NOT_RUN`. No hay Yosys/OpenLane instalado en este host y no se sintetizó. La cifra es una estimación por bloque, no un reporte de área. Si la síntesis excede 2 tiles, se recorta `nNonce` a 24 bits o se serializa el MAC (una multiplicación compartida) antes de tocar los pines.

### 4.5 Pinout Tiny Tapeout (rev 1, verificado contra el RTL)

| Pin | Dirección | Función en HK-1 |
|---|---|---|
| `clk` | in | reloj (objetivo ≥50 MHz) |
| `rst_n` | in | reset activo-bajo |
| `ui_in[7:0]` | in | `data`: byte de carga o `y` (Hilbert) |
| `uo_out[7:0]` | out | `result[7:0]` |
| `uio_in[2:0]` | in | `cmd[2:0]` |
| `uio_in[6:3]` | in | `arg[3:0]` (índice de byte, `p`, `x`, `depth`) |
| `uio_in[7]` | in | reservado, ignorado en rev 1 |
| `uio_out[7:0]` | out | `result[15:8]` |
| `uio_oe[7:0]` | out | `8'hFF` (los 8 bits son salida) |

Reparto real: 8 pines de entrada de datos + 5 de control = 13 de 16 disponibles; 16 de salida. Queda margen para un `valid`/`irq` en rev 2 sin cambiar el conector.

### 4.6 Verificación — estado real

| Etapa | Herramienta | Criterio | Estado | Evidencia |
|---|---|---|---|---|
| Simulación funcional RTL | Icarus Verilog 12.0 | bit-exacto contra modelo de referencia | **PASS** | `sim-log-20261103.txt`, 6.667 checks, 0 errores |
| Hilbert orden 8 (propiedades) | script Python sobre volcado del RTL | biyección 65.536 puntos + adyacencia Manhattan = 1 | **PASS** | 0 faltantes, 0 violaciones |
| Simulación de compuertas | netlist sky130 | mismos vectores, sin glitches | NOT_RUN | falta síntesis |
| Hardening | OpenLane / CI de TT | DRC/LVS limpios, ≥50 MHz, ≤2 tiles | NOT_RUN | sin toolchain local; va a CI |
| Silicio | TT devkit + Commander | `CHECK_NONCE` en 1M nonces, Hilbert y RFC contra tabla | NOT_RUN (2027) | depende del shuttle |

**Qué cubre la simulación (y qué no):**

- **MOD-108:** 5.000 nonces aleatorios de 32 bits + `0`, `108`, `108²`, `107`, `0xFFFFFFFF`, comparados contra `%` comportamental. 5.002 checks, 0 errores.
- **RFC MAC:** 8 caracteres (`0,1,2,65,127,128,200,255`) × 16 posiciones × 11 profundidades = 1.408 vectores contra el modelo entero con el mismo redondeo Q1.15. 0 errores.
- **Hilbert orden 4:** las 256 celdas, biyección completa + ancla `(0,0) → 0`, sin duplicados ni fuera de rango.
- **Hilbert orden 8:** 65.536 puntos volcados por el RTL y validados fuera del RTL (permutación completa y adyacencia entre índices consecutivos). **No está en el silicio de rev 1**: el orden 4 entra al chip por presupuesto de pines; el orden 8 queda como evidencia de que el algoritmo escala.
- **No cubierto:** timing, área, consumo, y todo lo que depende de la síntesis. La simulación funcional no dice nada sobre si cabe en 2 tiles.

**Lección de la corrida (queda documentada):** el primer testbench falló con 458 errores de Hilbert y 90 de MOD-108. Los dos eran bugs del testbench, no del RTL: `x` se mapeó a `uio_in[7:4]` cuando el RTL usa `[6:3]`, y las entradas cambiaban en el mismo flanco que el DUT muestrea (race). Corregido con `#1` antes del `posedge`. Un testbench que falla no prueba que el RTL esté mal; hay que aislar el modelo antes de tocar el diseño.

**Vectores de referencia congelados:** `SHA256SUMS.txt` en `~/build-scratch/hello-hk1/` (RTL, testbench, log y volcado Hilbert).

### 4.7 Cronograma realista

| Hito | Fecha objetivo | Nota |
|---|---|---|
| Congelar RTL + testbench | 2026-11-20 | antes del cierre SKY26d (~2026-12-16) |
| Hardening limpio | 2026-12-05 | deja margen para re-hardening |
| Submit SKY26d | 2026-12-10 | ventana de envío fija del shuttle |
| Fabricación | 2027 Q1–Q3 | 6–9 meses |
| Silicio en mano | 2027 Q3–Q4 | + PCBA y envío |

---

## 5. Fotónica y grafeno: qué haría falta de verdad

| Requisito | Estado | Qué falta |
|---|---|---|
| PDK de grafeno/MoS₂ | No existe abierto | Acuerdo con lab (CVD + e-beam) o fundición con línea 2D |
| PDK fotónico | Parcial (SiEPIC EBeam, layout) | Acceso a e-beam y caracterización óptica |
| Simulación FDTD | Abierta (Meep) | Modelo de guía + resonador, calibrado contra medición |
| MPW 28 nm | No disponible | Contrato de fundición; fuera de alcance |
| Caracterización | No disponible | Probe station, láser, analizador óptico |

**Decisión:** hasta que exista un partner de fundición, el bus plasmónico y el transistor de grafeno se publican como **arquitectura propuesta + simulación**, nunca como "diseñado" o "fabricado". Un paper que diga "GDSII listo" sin GDS es retirable por la propia conferencia.

---

## 6. Separación paper / patente / silicio

| Activo | Vehículo | Qué se puede afirmar | Qué NO |
|---|---|---|---|
| RFC | Paper + código | Algoritmo, perfil FAST/BALANCED/MAX, benchmarks **reproducidos** | 150:1 sin benchmark independiente |
| PoK nonce gate | HK-1 + paper | `nNonce % 108 == 0` y `KarmaHash ≤ target` en silicio | commitment ligado al header (actualmente es CERO; G5) |
| Hilbert 2D | HK-1 + paper | índice 2D en hardware, comparación con tabla | memoria N-dimensional completa |
| Acumulador armónico | HK-1 + paper | MAC Q1.15 con φ^-1 y LUT de recíprocos | compresión 150:1 |
| Bus plasmónico | Paper conceptual | modelo, requisitos, simulaciones FDTD | 1.2 TB/s medidos |
| Grafeno/MoS₂ | Patente provisional | estructura de dispositivo y método | enablement sin datos de fab |
| Integrated Trinity | Patente | combinación reivindicada | reducción de consumo "órdenes de magnitud" sin medición |

**Regla:** cada claim de un paper debe tener un artefacto ejecutable o un dato de silicio. Sin artefacto, el claim se marca como hipótesis.

---

## 7. Riesgos

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Cierre de shuttle antes del RTL | Pierde el ciclo (~6 meses) | congelar RTL el 2026-11-20; si no llega, esperar el siguiente shuttle |
| Área >2 tiles | Costo extra o rechazo | recortar UART/anchura; medir con OpenLane antes de pagar |
| Red inestable (hotspot) | Bloquea dependencias y Colab | ejecutar hardening en CI de GitHub, no local |
| Confundir simulación con silicio | Pérdida de credibilidad | matriz de verdad §2 en cada publicación |
| Commitment PoK en cero | Paper sobre base frágil | declarar el estado real y no reclamar binding hasta G5 |

---

## 8. Próximos pasos ejecutables

1. ~~RTL de HK-1 + testbench~~ — **DONE**: 4 módulos Verilog, testbench self-checking, PASS 6.667 checks (ver §4.6).
2. **Referencias doradas desde el código de consenso**: los vectores actuales usan un modelo propio del mismo algoritmo. Falta cruzar MOD-108 contra `pow.cpp` compilado y el MAC contra el kernel RFC real, no contra una reimplementación. — *siguiente*
3. **Síntesis y hardening en CI** (Yosys + OpenLane, GitHub Action de Tiny Tapeout): área real, timing, DRC/LVS. No local: el host no tiene toolchain ni RAM para el flow completo.
4. **Congelar pinout y congelar RTL** antes del cierre del shuttle (~2026-12-16). Cualquier cambio después invalida la simulación.
5. **Decisión de compra** del shuttle con cotización oficial; no antes de tener GDS limpio y reporte de área.
6. **Paper HK-1**: "Consensus primitive and harmonic datapath in open-silicon 130 nm", con resultados medidos. Hasta que haya silicio, el paper solo puede afirmar simulación.

---

## 9. Referencias

- Spec canónica: `~/Descargas/RADHIKA_CHAIN_HELLO_OS_CANONICAL_SPECIFICATIONS_AND_PAPER_PIPELINE.txt`
- Auditoría del kernel: `R07_HELLOOS_ANALYSIS.md` (stub conceptual, 36 archivos, ~1.500 LOC)
- Tiny Tapeout FAQ y portada (consultados 2026-11-03): área, pines, PDK, plazos, shuttles SKY26d/GF26c
- Gate PoK: `pow.cpp` / `karma.cpp` (verificado 2026-10-22, commitment cero)
- Nodo: `radhika-probe`, RPC 8432, cadena servible hasta 218.078 bloques
