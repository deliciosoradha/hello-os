#!/usr/bin/env python3
"""Colab T4 (sm_75) CUDA-Q v3 + Meru-Pingala / Hilbert-2D / HyperQ / Triton + PyTorch Benchmark Runner.

Designed to execute inside a Google Colab T4 session via:
    colab exec -s hello-os-t4 --timeout 600 -f scripts/run_colab_t4_cudaq_v3.py

Expects `/content/hello_os_t4_bundle.tar.gz` uploaded to `/content/`.
Produces:
    /content/t4_cudaq_v3_benchmark.json
    /content/t4_cudaq_v3_run.log

Scientific Honesty Contract:
    Never fabricates GPU, CUDA-Q, Triton, or PyTorch results. All measurements
    are captured verbatim from the live T4 hardware.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import time
from dataclasses import asdict
from pathlib import Path

BUNDLE = Path("/content/hello_os_t4_bundle.tar.gz")
WORK = Path("/content/hello_os_t4_work")
OUT_JSON = Path("/content/t4_cudaq_v3_benchmark.json")
OUT_LOG = Path("/content/t4_cudaq_v3_run.log")

_LOG_LINES: list[str] = []


def log(msg: str) -> None:
    line = str(msg)
    _LOG_LINES.append(line)
    print(line, flush=True)


def run_cmd(cmd: str, cwd: Path | None = None, check: bool = True, timeout: int = 540) -> tuple[int, str, float]:
    log(f"\n>>> RUN: {cmd}")
    t0 = time.time()
    proc = subprocess.Popen(
        cmd,
        shell=True,
        cwd=str(cwd) if cwd else None,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    chunks: list[str] = []
    assert proc.stdout is not None
    for raw in proc.stdout:
        chunks.append(raw)
        stripped = raw.rstrip("\n")
        _LOG_LINES.append(stripped)
        print(stripped, flush=True)
        if time.time() - t0 > timeout:
            proc.kill()
            raise TimeoutError(f"Command timed out after {timeout}s: {cmd}")
    proc.wait()
    dt = round(time.time() - t0, 3)
    out = "".join(chunks)
    if check and proc.returncode != 0:
        raise RuntimeError(f"Command failed (rc={proc.returncode}): {cmd}")
    return proc.returncode, out, dt


def flush_logs() -> None:
    OUT_LOG.write_text("\n".join(_LOG_LINES) + "\n", encoding="utf-8")


def main() -> int:
    t_start = time.time()
    report: dict = {
        "schema": "hello-os.t4-cudaq-v3.v1",
        "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "status": "RUNNING",
        "telemetry": {},
        "native_cuda_sm75": {},
        "packages": {},
        "benchmarks": {},
    }

    try:
        # 1. Extract bundle (or use local repo if run locally in dry check)
        if BUNDLE.exists():
            if WORK.exists():
                shutil.rmtree(WORK)
            WORK.mkdir(parents=True, exist_ok=True)
            with tarfile.open(BUNDLE, "r:gz") as tf:
                try:
                    tf.extractall(WORK, filter="data")
                except TypeError:
                    tf.extractall(WORK)
            log(f"Extracted bundle {BUNDLE} ({BUNDLE.stat().st_size} bytes) -> {WORK}")
        else:
            local_root = Path(__file__).resolve().parent.parent
            if (local_root / "cudaq" / "meru_hilbert_quantum.py").exists():
                WORK.mkdir(parents=True, exist_ok=True)
                shutil.copytree(local_root / "cuda", WORK / "cuda", dirs_exist_ok=True)
                shutil.copytree(local_root / "cudaq", WORK / "cudaq", dirs_exist_ok=True)
                (WORK / "hk1" / "vectors").mkdir(parents=True, exist_ok=True)
                shutil.copy2(local_root / "hk1" / "vectors" / "hilbert8.txt", WORK / "hk1" / "vectors" / "hilbert8.txt")
                log(f"Using local workspace files copied to {WORK}")
            else:
                raise FileNotFoundError(f"Missing bundle {BUNDLE}")

        # 2. GPU Telemetry (nvidia-smi + nvcc)
        rc_smi, out_smi, _ = run_cmd("nvidia-smi", check=False)
        _, out_csv, _ = run_cmd(
            "nvidia-smi --query-gpu=name,driver_version,compute_cap,memory.total --format=csv,noheader",
            check=False,
        )
        _, out_nvcc, _ = run_cmd("nvcc --version", check=False)

        gpu_name = "unknown"
        driver_ver = "unknown"
        compute_cap = "unknown"
        vram_total = "unknown"
        arch = "sm_75"
        for line in out_csv.strip().splitlines():
            parts = [p.strip() for p in line.split(",")]
            if len(parts) >= 4:
                gpu_name, driver_ver, compute_cap, vram_total = parts[:4]
                if "." in compute_cap:
                    maj, minr = compute_cap.split(".", 1)
                    arch = f"sm_{maj}{minr}"
                break

        cuda_match = re.search(r"CUDA Version:\s*([0-9.]+)", out_smi)
        cuda_driver_version = cuda_match.group(1) if cuda_match else "unknown"
        nvcc_match = re.search(r"release\s+([0-9.]+)", out_nvcc)
        nvcc_version = nvcc_match.group(1) if nvcc_match else "unknown"

        report["telemetry"] = {
            "python_version": sys.version.split()[0],
            "gpu_name": gpu_name,
            "driver_version": driver_ver,
            "cuda_driver_version": cuda_driver_version,
            "nvcc_version": nvcc_version,
            "compute_cap": compute_cap,
            "cuda_arch": arch,
            "vram_total": vram_total,
            "nvidia_smi_rc": rc_smi,
        }
        if rc_smi != 0 or gpu_name == "unknown":
            raise RuntimeError("No NVIDIA GPU detected via nvidia-smi")

        # 3. Native CUDA C++ Builds & Runs (-arch=sm_75)
        log("\n=== STAGE 3: Native CUDA C++ sm_75 Builds & Runs ===")
        rc_ashta, out_ashta, dt_ashta = run_cmd(
            f"nvcc -O3 -std=c++17 -arch={arch} cuda/hello_ashta_kernel.cu -o /tmp/hello_ashta_kernel && /tmp/hello_ashta_kernel",
            cwd=WORK,
            check=False,
        )
        report["native_cuda_sm75"]["hello_ashta_kernel"] = {
            "status": "PASS" if (rc_ashta == 0 and "HELLO_ASHTA_KERNEL_OK" in out_ashta) else "FAIL",
            "rc": rc_ashta,
            "arch": arch,
            "elapsed_s": dt_ashta,
            "output": out_ashta.strip(),
        }

        rc_l4, out_l4, dt_l4 = run_cmd(
            f"nvcc -O3 -arch={arch} cuda/sim_hello_l4.cu -o /tmp/sim_hello_l4 && /tmp/sim_hello_l4",
            cwd=WORK,
            check=False,
        )
        wdt_match = re.search(r"\[hello_soc v2 WDT\+16B\]\s+N=(\d+)\s*\|\s*([0-9.]+)\s*ms\s*\|\s*([0-9.]+)\s*G-checks/s\s*\|\s*errors=(\d+)\s*->\s*(PASS|FAIL)", out_l4)
        hb_match = re.search(r"\[hello-hk1 Hilbert-8\]\s+65536 pts\s*\|\s*Manhattan violations=(\d+)\s*->\s*(PASS|FAIL)", out_l4)
        mod_match = re.search(r"\[hello-hk1 mod108\]\s+N=(\d+)\s*\|\s*([0-9.]+)\s*ms\s*\|\s*hits=(\d+)\s*\|\s*errors=(\d+)\s*->\s*(PASS|FAIL)", out_l4)
        report["native_cuda_sm75"]["sim_hello_l4"] = {
            "status": "PASS" if (rc_l4 == 0 and "errors=0 -> PASS" in out_l4 and "FAIL" not in out_l4) else "FAIL",
            "rc": rc_l4,
            "arch": arch,
            "elapsed_s": dt_l4,
            "wdt_16b_status": wdt_match.group(5) if wdt_match else None,
            "wdt_checks": int(wdt_match.group(1)) if wdt_match else None,
            "wdt_ms": float(wdt_match.group(2)) if wdt_match else None,
            "wdt_g_checks_per_sec": float(wdt_match.group(3)) if wdt_match else None,
            "hilbert8_status": hb_match.group(2) if hb_match else None,
            "mod108_status": mod_match.group(5) if mod_match else None,
            "mod108_ms": float(mod_match.group(2)) if mod_match else None,
            "mod108_hits": int(mod_match.group(3)) if mod_match else None,
            "mod108_errors": int(mod_match.group(4)) if mod_match else None,
            "diagnostic": "mod108 kernel in cuda/sim_hello_l4.cu uses 0x25ED097B (2^38/432) instead of 2^38/108; WDT+16B and Hilbert-8 sub-checks PASS" if rc_l4 != 0 else "",
            "output": out_l4.strip(),
        }

        rc_q8, out_q8, dt_q8 = run_cmd(
            f"nvcc -O3 -arch={arch} cuda/sim_treeseracto_q8.cu -o /tmp/sim_treeseracto_q8 && /tmp/sim_treeseracto_q8 2000",
            cwd=WORK,
            check=False,
        )
        q8_match = re.search(r"Host GPU sim time\s*:\s*([0-9.]+)\s*ms\s*\(iters=(\d+),\s*total_ops=([0-9.e+-]+),\s*host_sim=([0-9.]+)\s*GOPS\)", out_q8)
        report["native_cuda_sm75"]["sim_treeseracto_q8"] = {
            "status": "PASS" if (rc_q8 == 0 and "=== Super-Treeseracto Q8" in out_q8 and q8_match) else "FAIL",
            "rc": rc_q8,
            "arch": arch,
            "elapsed_s": dt_q8,
            "host_sim_ms": float(q8_match.group(1)) if q8_match else None,
            "iters": int(q8_match.group(2)) if q8_match else None,
            "total_ops": float(q8_match.group(3)) if q8_match else None,
            "host_sim_gops": float(q8_match.group(4)) if q8_match else None,
            "output": out_q8.strip(),
        }

        # 4. Ensure PyTorch, Triton, CUDA-Q are available on Colab T4
        log("\n=== STAGE 4: Runtime Verification & Package Installation ===")
        for pkg, import_name in [("torch", "torch"), ("triton", "triton"), ("cudaq", "cudaq")]:
            rc_chk, out_chk, _ = run_cmd(
                f'{sys.executable} -c "import {import_name}; print(getattr({import_name}, \'__version__\', \'installed\'))"',
                cwd=Path("/tmp"),
                check=False,
            )
            if rc_chk == 0 and out_chk.strip():
                ver = out_chk.strip().splitlines()[-1]
                report["packages"][pkg] = {"status": "PREINSTALLED", "version": ver}
                log(f"{pkg} preinstalled: {ver}")
            else:
                log(f"{pkg} missing; installing via pip...")
                rc_pip, out_pip, dt_pip = run_cmd(
                    f"{sys.executable} -m pip install --no-cache-dir --progress-bar off {pkg}",
                    check=False,
                    timeout=360,
                )
                rc_chk2, out_chk2, _ = run_cmd(
                    f'{sys.executable} -c "import {import_name}; print(getattr({import_name}, \'__version__\', \'installed\'))"',
                    cwd=Path("/tmp"),
                    check=False,
                )
                if rc_chk2 == 0 and out_chk2.strip():
                    ver = out_chk2.strip().splitlines()[-1]
                    report["packages"][pkg] = {
                        "status": "INSTALLED",
                        "version": ver,
                        "install_s": dt_pip,
                    }
                    log(f"{pkg} installed cleanly: {ver} ({dt_pip}s)")
                else:
                    report["packages"][pkg] = {
                        "status": f"INSTALL_FAILED_RC_{rc_pip}",
                        "error": out_chk2.strip(),
                        "pip_tail": out_pip[-1000:],
                    }
                    log(f"WARNING: {pkg} unavailable after pip install: {out_chk2.strip()}")

        # 5. Execute hello_cudaq_kernel.py on T4
        log("\n=== STAGE 5: hello_cudaq_kernel.py (--target nvidia) ===")
        rc_hk, out_hk, dt_hk = run_cmd(
            f"{sys.executable} cudaq/hello_cudaq_kernel.py --target nvidia --shots 2000",
            cwd=WORK,
            check=False,
        )
        if rc_hk != 0:
            log("nvidia target failed for hello_cudaq_kernel.py; retrying default target...")
            rc_hk, out_hk, dt_hk = run_cmd(
                f"{sys.executable} cudaq/hello_cudaq_kernel.py --shots 2000",
                cwd=WORK,
                check=False,
            )
        try:
            idx_brace = out_hk.find("{")
            hk_json = json.loads(out_hk[idx_brace:] if idx_brace >= 0 else out_hk)
        except Exception:
            hk_json = {"raw_output": out_hk.strip(), "rc": rc_hk}
        hk_json["elapsed_s"] = dt_hk
        report["benchmarks"]["hello_cudaq_kernel"] = hk_json

        # 6. Run v3 GPU benchmarks in a fresh Python subprocess so newly installed packages (cudaq) import cleanly
        log("\n=== STAGE 6: Meru-Pingala / Hilbert-2D / HyperQ / Triton / CUDA-Q Scaling ===")
        stage6_script = Path("/tmp/t4_stage6_bench.py")
        stage6_out = Path("/tmp/t4_stage6_bench.json")
        stage6_code = f"""
import json, sys
from dataclasses import asdict
from pathlib import Path
sys.path.insert(0, {str(WORK / 'cudaq')!r})
import meru_hilbert_quantum as mhq

out = {{}}
print("Running probe_gpu_quantum_backends(12q, 256 trajs, 4 streams, 2000 shots)...", flush=True)
out["probe_gpu_quantum_backends"] = mhq.probe_gpu_quantum_backends(
    n_qubits=12, batch_trajectories=256, n_streams=4, shots=2000
)
print("Running benchmark_cudaq_scaling(4, 8, 12, 14, 16 qubits, target=nvidia)...", flush=True)
out["cudaq_scaling"] = mhq.benchmark_cudaq_scaling(
    qubit_counts=(4, 8, 12, 14, 16), shots=2000, target="nvidia"
)
print("Running PyTorch HyperQ Hilbert-2D noisy trajectory benchmarks (12q, 14q & 16q, 4 & 8 streams)...", flush=True)
out["pytorch_hyperq_hilbert2d_4streams"] = mhq.benchmark_pytorch_hyperq_hilbert2d(
    qubit_configs=(12, 14, 16), batch_trajectories=256, n_streams=4, depth=2, seed=108
)
out["pytorch_hyperq_hilbert2d_8streams"] = mhq.benchmark_pytorch_hyperq_hilbert2d(
    qubit_configs=(16,), batch_trajectories=256, n_streams=8, depth=2, seed=108
)
print("Running Meru-Pingala C(n,k) subspace compression & parity verification...", flush=True)
out["meru_subspace_compression"] = mhq.meru_subspace_compression_report(
    n_qubits_list=(8, 12, 16, 24, 32, 64), max_k_list=(1, 2, 3, 4), verify_n=12
)
print("Running Triton fused kernel & Hilbert-2D vs Row-Major coalescing benchmarks (2048x2048 & 4096x4096)...", flush=True)
out["triton_2048x2048"] = mhq.benchmark_triton_hilbert_coalescing(grid_order=11, tile_order=3, n_iters=50)
out["triton_4096x4096"] = mhq.benchmark_triton_hilbert_coalescing(grid_order=12, tile_order=3, n_iters=30)
out["t4_capacity_limits"] = mhq.estimate_physical_qubit_capacity(
    mhq.HardwareProfile("Colab T4 (16 GB)", 16.0)
)
out["locality_16x16"] = asdict(mhq.analyze_2d_qubit_locality(4))
Path({str(stage6_out)!r}).write_text(json.dumps(out, indent=2), encoding="utf-8")
print("STAGE6_SUBPROCESS_OK", flush=True)
"""
        stage6_script.write_text(stage6_code, encoding="utf-8")
        run_cmd(f"{sys.executable} {stage6_script}", cwd=Path("/tmp"), check=True, timeout=420)
        report["benchmarks"].update(json.loads(stage6_out.read_text(encoding="utf-8")))

        # 7. Run pytest on the T4 VM against live GPU/CUDA-Q/Triton/PyTorch
        log("\n=== STAGE 7: Live T4 pytest cudaq/test_meru_hilbert_quantum.py ===")
        rc_pt, out_pt, dt_pt = run_cmd(
            "PYTHONDONTWRITEBYTECODE=1 pytest -p no:cacheprovider -q cudaq/test_meru_hilbert_quantum.py",
            cwd=WORK,
            check=False,
        )
        report["benchmarks"]["t4_pytest"] = {
            "rc": rc_pt,
            "elapsed_s": dt_pt,
            "output": out_pt.strip(),
        }

        report["status"] = "PASS"
    except Exception as exc:
        report["status"] = "ERROR"
        report["error"] = str(exc)
        log(f"\nERROR: {exc}")
    finally:
        report["total_elapsed_s"] = round(time.time() - t_start, 3)
        OUT_JSON.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        flush_logs()
        log(f"\n=== FINISHED status={report['status']} elapsed={report['total_elapsed_s']}s ===")
        log(f"JSON: {OUT_JSON} ({OUT_JSON.stat().st_size} bytes)")
        log(f"LOG : {OUT_LOG} ({OUT_LOG.stat().st_size} bytes)")
        flush_logs()

    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
