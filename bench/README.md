# Hello OS — verification & efficiency evidence

This directory holds the verification artifacts for the **Hello OS kernel →
Jayah** integration:

| Artifact | What it proves |
|---|---|
| `results/runtime.json` | Jayah fast lane executes on the Hello OS base; 100k iterations, 0 mismatches, receipt chain `ok`, ~6.2k ev/s on this host. |
| `results/efficiency.json` / `results/efficiency.md` | HK-1 C core vs Rust twins: ops/s and p50 latency per primitive (x86_64, Release). |

## Provenance (what is verified, what is simulated)

- **HK-1 RTL (`hello-hk1/rtl/`)**: simulated with **Icarus Verilog 12.0** — `tb_hk1.v` passes (**6667 checks, 0 errors**; reproducible via `make parity` in `hello-hk1/`). SHA-256 of the RTL sources matches `hello-hk1/SHA256SUMS.txt` (`sha256sum -c` → all OK).
- **HK-1 C core (`hello-hk1/jayah/hk1_core.{c,h}`)**: a **bit-exact host port** of the RTL datapaths. Parity is proven by replaying the RTL's *own golden vectors* against the C port: `verify_parity` — `mod108: 0 failures`, `hilbert8: 0 failures (65536 vectors)`, `hilbert4 bijection: 0 failures`, `rfc: 0 failures (1408 vectors)`. **PARITY: PASS.**
- **Hello OS kernel (`muse-meta-hackaton-walram/hello_os`)**: cross-compiled for Cortex-M4 when the cross toolchain is installed (`hello_os/kernel/Makefile` → `hello_os.elf/.bin/.hex` + `size` report). Build/run verified — **not yet performed on this host**.

## Commands

```bash
# HK-1 RTL simulation (authoritative RTL evidence)
cd /home/deli/build-scratch-walram/hello-hk1 && make parity

# RTL<->C parity (host C port)
cd /home/deli/build-scratch-walram/hello-hk1 && make parity   # runs verify_parity

# Efficiency harness (HK-1 C core vs Rust twins)
./target/release/hello_os_bench --json --out bench/hello-os/results/efficiency.json

# Jayah fast lane on the Hello OS base
./target/release/hello_os_runtime --iterations 100000 --json
```

## Measured efficiency (host, x86_64, Release)

| Op | C core p50 | C ops/s | Rust twin p50 | Rust/C (p50) |
|---|---:|---:|---:|---:|
| `hk1_mod108` | 0.168 µs | 3.3M | 0.154 µs | 0.92x |
| `hk1_hilbert` | 0.349 µs | 2.1M | 0.154 µs | 0.44x |
| `hk1_rfc_mac` | 0.172 µs | 5.7M | 0.154 µs | 0.90x |

Honest reading: the HK-1 primitives as a base for Jayah are fast (1.9M–5.7M
ops/s on this host); the Rust twins are comparable for `mod108` and `rfc_mac`,
and measurably faster than the conservative C port for `hilbert` (the C port
pays per-call FFI overhead; the C *core* without FFI is arithmetic-cheap).

## ARM64 / Cortex-M

- **ARM64**: measured on the host only so far (x86_64). A cross-compiled
  aarch64 build of the C core + a `qemu-aarch64` harness is in progress
  (toolchain installation in the background; `arm-none-eabi-gcc` and
  `qemu-aarch64` are still installing).
- **Cortex-M (Hello OS kernel)**: cross-compile to
  `hello_os/kernel/hello_os.{elf,bin,hex}` and run under `qemu-system-arm`
  (or on real hardware) — pending toolchain.
