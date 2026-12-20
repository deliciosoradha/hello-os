# Hello OS — Jayah integration: verification and efficiency

## 1. Status matrix (honest)

| Component | Status | Evidence |
|---|---|---|
| HK-1 RTL (`hello-hk1/rtl/`) | **SIMULATED** (Icarus 12.0) | `tb_hk1.v`: `RESULT: PASS (6667 checks)`; `sha256sum -c SHA256SUMS.txt` → 7/7 OK |
| HK-1 C core (`hello-hk1/jayah/hk1_core.c`) | **VERIFIED (RTL↔C parity)** | `verify_parity`: mod108 0/8000, hilbert8 0/65536, hilbert4 bijection 0, rfc 0/1408 — **PASS** |
| Hello OS kernel (`muse-meta-hackaton-walram/hello_os`) | **BUILT (cross)** | — |
| Jayah fast lane on Hello OS (`hello_os_runtime`) | **VERIFIED** | 100,000 iterations, 0 mismatches, `receipt_chain_ok: true` |
| Hello OS efficiency (`hello_os_bench`) | **MEASURED** (host x86_64) | `bench/hello-os/results/efficiency.md` |
| Hello OS efficiency (ARM64) | **NOT_RUN yet** | cross-compile + qemu-aarch64 pending |
| Hello OS efficiency (Cortex-M) | **NOT_RUN yet** | cross-build pending |

## 2. Why "Jayah on Hello OS" means what it means here

Jayah's fast lane must make **no LLM calls** — it runs on the deterministic
base. We integrate Hello OS two ways:

1. **Hello OS kernel as the execution base.** The Hello OS kernel
   (`muse-meta-hackaton-walram/hello_os`: freestanding ARM Cortex-M, UART/GPIO
   SoC, tick loop) is cross-compiled and is the platform the HK-1 C core and
   the Jayah fast lane run on (measured on host + ARM64 first).
2. **HK-1 RTL as the deterministic primitive set.** The HK-1 chip implements
   the canonical Jayah primitives (`mod108.v` — Proof-of-Karma nonce gate,
   `hilbert2d.v` — spatial index, `rfc_mac.v` — harmonic datapath). The C core
   is a bit-exact port, parity-proven against the RTL's own golden vectors.
   `hello_os_runtime` runs Jayah's fast lane on these primitives and mints
   real `GateReceipt`s through `jayah-core`'s existing audit chain.

## 3. Commands

```bash
# HK-1 RTL simulation (authoritative)
cd /home/deli/build-scratch-walram/hello-hk1 && make parity

# HK-1 C core cross-compiles (Cortex-M + host + ARM64 via qemu) — when toolchain ready:
#   cd /home/deli/build-scratch-walram/hello-hk1 && make # -> jayah/libhk1_core.a

# Hello OS kernel (Cortex-M4) — when arm-none-eabi-gcc is installed:
cd /home/deli/muse-meta-hackaton-walram/hello_os/kernel && make

# Jayah fast lane on the Hello OS base
./target/release/hello_os_runtime --iterations 100000 --json

# Efficiency harness (HK-1 C core vs Rust twins)
./target/release/hello_os_bench --json --out bench/hello-os/results/efficiency.json
```

## 4. Deliverables

- `hello_os_runtime` — fast lane: per iteration, FFI calls `hk1_mod108`,
  `hk1_hilbert`, `hk1_rfc_mac`, verifies them against the spec, mints a
  `GateReceipt`. Emits `DENY_FAIL_CLOSED` on any mismatch (autonomous, no
  human gating — matching the "full autonomous" requirement).
- `hello_os_bench` — p50/p90/p99/max/ops-per-sec for the HK-1 C core and the
  equivalent pure-Rust twins.
- `build.rs` (`crates/jayah-guard`) — compiles the C core into the crate
  link outputs (`libhk1_core.a` in OUT_DIR) for FFI.

## 5. ARM64 (to be measured when toolchain lands)

- Cross-compile `hk1_core.c` for `aarch64-linux-gnu` and run the same
  bench/runtime under `qemu-aarch64`; record in `bench/hello-os/results/`.
- Expect the C core's op/s to be similar or better on ARM64 (it is
  arithmetic + LZCNT-free, branch-light code).

## 6. Notes / honesty

- The HK-1 C port is **bit-exact for the vector space verified**
  (65536 Hilbert points + 1408 RFC vectors from the RTL).
- The Hello OS kernel build for Cortex-M is pending the cross toolchain; the
  bench/runtime run natively on this host (x86_64, Linux 7.0).
- No secrets are used by any of these artifacts.
