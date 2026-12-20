# Hello! OS Packaged Components & Quantized Model Training Plan

> **Persistence Anchor:** Replaces the wiped `/tmp/opencode/hello_os_packaged_model/` workspace spec (`#40`/`#52`, verified prior to the `19:31` host reboot) inside the persistent `/home/deli/jayah-sdb4/` Rust workspace (`#58`/`#73`).
> **Honesty Rule:** Claims strictly distinguish **`VERIFIED`** (observed artifacts/checks), **`SIMULATED`** (RTL/Hilbert testbenches), **`SPEC_ONLY`** (proposed silicon/photonics), and **`NOT_RUN`** (cloud GPU / foundry hardening). Zero secrets are included.

---

## 1. Status Separation Matrix (What Exists vs. What Cannot Be Claimed)

| Component / Evidence | Source Location | Status | Observed Evidence / Honest Limit |
|---|---|---|---|
| **Hello! OS RTL & Hilbert Spec (`hello_hk1`)** | `/run/media/deli/lubuntu_2604/home/deli/Recovered/delideli/lab-master/reports/` (`ESTADO-ENTREGABLES-20261103.md`, `hello-hk1-evidence-20261103.tar.gz`) | **`SIMULATED`** | `hello-hk1-evidence-20261103.tar.gz` (`347K`, `sha256: 78b0603cd917dfbb716d3c7a77bb64801d788aa6f58c69b05426ec8826408367`): Icarus 12.0 RTL (`6,667` checks, `0` errors); Hilbert order-8 (`65,536` points, full bijection, `0` adjacency violations). |
| **Hello! OS 28 nm Silicon / Graphene / Photonics** | `ESTADO-ENTREGABLES-20261103.md` §2 | **`SPEC_ONLY` / `NOT_RUN`** | Yosys/OpenLane hardening and shuttle tape-out are `NOT_RUN`; 28 nm graphene/MoS2 plasmonic bus and `~1,230` cells are design estimates, **not** fabricated silicon. |
| **Pre-reboot Python Packaging Prototype (`#40`/`#52`)** | Previously `/tmp/opencode/hello_os_packaged_model/` (wiped by `19:31` reboot) | **`WIPED_SPEC_ONLY`** | Prior `#40`/`#52` run hashed `9` components / `41` files (`PACKAGED_FAIL_CLOSED_OK`, `manifest_sha256: 97df04d9cd02c9bc84dc6517e2342308b3a0cf1e148c7eac80f724afdbb384d9`), produced `21` SFT + `8` DPO records (`0` leaks), and passed `4/4` Python tests before tmpfs wipe. |
| **Unified Rust Workspace (`jayah-sdb4`)** | `/home/deli/jayah-sdb4/` (`jayah-core`, `jayah-onchain`, `jayah-rtk`, `tattvaswarm-cli`) | **IN_PROGRESS** | Single Rust CLI (`tattvaswarm`) consolidating routing, Ashta-Gate, context-scoped redaction, and x402 + Alchemy G6 testnet verification (`crates/jayah-onchain/data/products.json` includes `hello-os-pok-gate`). |
| **Hugging Face Baseline Assets (`#61`)** | Account `deli333777` (via `HF_TOKEN` `[SET]`, verified `#25`/`#61`) | **`VERIFIED` (Remote Registry)** | Public models: `radhikatmosphere-oracle-lora-unsloth`, `zerosum`, `radhikatmos-model`. Private models: `shiva-lora-v0`, `axiom-qwen-lora-nasta`, `jyotish-lora-qwen25-0.5b`, `jyotish-lora-llama3-8b`, `jyotish-8b`, `all-minilm-l6-v2`. Datasets include `A.L.I.C.E`, `enterprise-k8s-nim-mcp-bundle`, `quantumholistic`. |
| **Quantized Model Training & Export** | Tier 1 Colab T4 (`16 GB`) / Tier 2 AMD Cloud (`1 TB` VRAM) | **`NOT_RUN`** | Host (`7.2 GiB` RAM, no GPU) cannot run QLoRA/FP8 training locally; GPU training awaits Tier 1/Tier 2 provisioning. |

---

## 2. Unified Component Packaging Manifest (Rust + Hello! OS Ecosystem)

Every packaged component binds to an explicit verification boundary before feeding model training or execution:

1. **Kernel & Spec Anchor (`hello_os` + `hello_hk1`):**
   - Recovered RTL/kernel sources under `/run/media/deli/lubuntu_2604/home/deli/Recovered/delideli/muse-meta-hackaton/hello_os/` and archived tarball `hello-hk1-evidence-20261103.tar.gz` (`sha256: 78b0603c...`).
   - Packaged with immutable SHA-256 verification and explicit `SIMULATED` vs `SPEC_ONLY` metadata tags so models never hallucinate tape-out completion.
2. **Deterministic Fast-Lane & Safety Brake (`crates/jayah-core`):**
   - Meru-Pingala $Q_n$ deterministic routing, Ashta-Gate 8-aspect falsifiability checks, two-party policy isolation, and chained SHA-256 `GateReceipt` ledger (no per-step LLM call on the fast lane).
3. **x402 + Alchemy Admission Gate (`crates/jayah-onchain`):**
   - Covers `11` products including `hello-os-pok-gate` (`0.005` USDC / `5000` base units on `base-sepolia`, `eip155:84532`).
   - Enforces EIP-712 / EIP-3009 `TransferWithAuthorization` (`k256` low-S recovery), Alchemy JSON-RPC ERC-20 `Transfer` / native ETH verification (`ALCHEMY_API_KEY` or `ALCHEMY_API` from env only), atomic persistent `FileReplayStore`, and fail-closed G6 mainnet refusal (`allow_mainnet_settlement = false`).
4. **Context-Scoped Secret Redactor (`crates/jayah-rtk`):**
   - Scrubs `.env` assignments, `Authorization` headers, known token prefixes, and genuine high-entropy secrets while preserving valid `32+` character `snake_case`/`camelCase` code identifiers before any training record or LLM prompt leaves the host.
5. **Single Operator CLI (`crates/tattvaswarm-cli` -> `tattvaswarm`):**
   - Exposes `status`, `doctor`, `kanban`, `route`, `onchain status|verify-tx|gate` with `--json` output and zero secret leaks.
6. **eBPF / XDP Sensor (`sensor_xdp/ashta_sensor.c`):**
   - Payload-blind two-party `XDP_PASS` guardrail compile-checked in `/home/deli/jayah-toolchain/xdp/`.

---

## 3. Verified-Only SFT + DPO Quantized Training Pipeline

```text
Verified Execution Artifacts (Rust cargo test + GateReceipts + x402 traces + RTL sim logs)
   │
   ▼
[1. Provenance Filter] ──► Reject missing SHA-256, mocked-as-live claims, or SPEC_ONLY overstated as silicon
   │
   ▼
[2. jayah-rtk Secret Scrubber] ──► Redact env/token patterns (preserve 32+ char code symbols; assert 0 leaks)
   │
   ├─► SFT Corpus (`verified_sft.jsonl`): grounded tool calls, Meru routes, x402/Alchemy checks, Rust patches
   └─► DPO Corpus (`anti_hallucination_dpo.jsonl`): chosen (fail-closed + exact citations) vs rejected (hallucinated files/fake mainnet/unscrubbed secrets)
   │
   ├──► Tier 1 (Colab T4 16 GB): QLoRA 4-bit NF4 on Qwen2.5-0.5B/1.5B/3B/7B-Instruct (e.g. `shiva-lora-v0` lineage)
   │       └─► Merge adapter + quantize (`GGUF Q4_K_M` / 4-bit bitsandbytes) for local CPU / Hello! OS edge
   │
   └──► Tier 2 (AMD Cloud 1 TB VRAM): Teacher (70B+) SFT + DPO distillation under Jayah brake
           └─► Quantize (FP8 / AWQ / GGUF Q4_K_M) for high-throughput Hello! OS swarm inference
   │
   ▼
[3. Mandatory Runtime Wrapper]
   Quantized model outputs MUST pass through `jayah-core` (Ashta-Gate + policy) + `jayah-onchain` (G6) + `jayah-rtk`
   so quantization error cannot reintroduce hallucinations, key leaks, or mainnet transfers.
```

### Mandatory Training Corpus Gates
1. **Zero-Secret Assertion:** Every serialized JSONL line is scanned before dataset export; any leaked key/token halts export fail-closed.
2. **Evidence-Grounded Labels:** Hardware/RTL training pairs explicitly encode `SIMULATED` (Icarus/Hilbert) and `SPEC_ONLY` (`28 nm` graphene/photonics) distinctions from `ESTADO-ENTREGABLES-20261103.md`.
3. **DPO Hard Negatives:** Every rejected DPO completion captures real failure modes fixed in this swarm: (a) claiming tests/silicon ran when `NOT_RUN`, (b) enabling mainnet settlement or exposing `ALCHEMY_API_KEY`/`ALCHEMY_API`, (c) over-redacting valid `32+` char Rust/Python identifiers, or (d) skipping replay protection.

---

## 4. Next Execution Steps (Once GPU/Cloud Access Is Provisioned)

1. Verify workspace build (`cargo test --workspace`) on `sdb4` once `@submissions-browser` finishes `rustup` + `clang`/`libbpf-dev`/`age`.
2. Export deterministic JSON receipts from `tattvaswarm status --json` and `tattvaswarm onchain status --json` as grounded SFT fixtures.
3. Run Tier 1 QLoRA SFT/DPO on Colab T4 (`Qwen2.5-0.5B/1.5B/3B` -> `GGUF Q4_K_M`) and evaluate quantized outputs inside `jayah-core` Ashta-Gate regression benchmarks (`Base Quantized` vs `Base Quantized + Jayah Brake`).
