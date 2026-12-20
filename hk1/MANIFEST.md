# HK-1 — RTL y evidencia de simulación

**Fecha:** 2026-11-03
**Diseño:** test-chip "Karma Gate" para Tiny Tapeout (SkyWater 130 nm)
**Estado:** RTL simulado PASS · síntesis/hardening NOT_RUN · silicio NOT_RUN

## Contenido

| Archivo | Qué es |
|---|---|
| `rtl/mod108.v` | Gate PoK: `nNonce % 108 == 0` (32 bits, constante → multiply-shift) |
| `rtl/hilbert2d.v` | Índice Hilbert 2D parametrizable (`ORDER=4` en silicio, `ORDER=8` simulado) |
| `rtl/rfc_mac.v` | MAC Q1.15 de un paso RFC: `(char·432/(p+1))·φ^-d`, saturado a 16 bits |
| `rtl/hk1_top.v` | Top con pinout Tiny Tapeout, interfaz paralela (sin UART) |
| `tb/tb_hk1.v` | Testbench self-checking (Icarus Verilog 12.0) |
| `sim-log-20261103.txt` | Log canónico de la corrida |
| `vectors/hilbert8.txt` | Volcado del RTL: 65.536 líneas `índice x y` |
| `SHA256SUMS.txt` | Hashes de todo lo anterior |

## Reproducir

```bash
cd hello-hk1
iverilog -g2005 -o tb_hk1.vvp rtl/*.v tb/tb_hk1.v
vvp tb_hk1.vvp +dump
sha256sum -c SHA256SUMS.txt
```

Salida esperada:

```
mod108: 5002 checks, 0 errors
rfc: cumulative 6410 checks, 0 errors
hilbert4: cumulative 6667 checks, 0 errors
hilbert8: 65536 puntos volcados
RESULT: PASS (6667 checks)
```

## Validación externa de Hilbert orden 8

El volcado se valida fuera del RTL: 65.536 índices únicos (0..65535), sin faltantes, y cada índice consecutivo cae en una celda adyacente (Manhattan = 1). Resultado: **0 violaciones**.

## Qué NO prueba

- Timing, área, consumo: requieren síntesis (Yosys/OpenLane). El presupuesto de ~1.230 celdas es estimación.
- Equivalencia con `pow.cpp` y el kernel RFC reales: los vectores usan un modelo propio del mismo algoritmo.
- El orden 8 no está en el silicio de rev 1 (solo orden 4, por presupuesto de pines).
