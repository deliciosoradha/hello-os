#!/usr/bin/env python3
"""Unified Hello OS v2 + HK-1 Colab L4 (sm_89) + ASAP7 (7nm) execution pipeline."""
import glob
import gzip
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import time
from pathlib import Path

WORK = Path("/content/hello_os_work")
RES = Path("/content/results")
RES.mkdir(parents=True, exist_ok=True)

summary = {
    "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    "stages": {},
}


def run(cmd, cwd=None, log_name=None, check=True, timeout=600):
    print(f"\n>>> RUN: {cmd}", flush=True)
    t0 = time.time()
    proc = subprocess.Popen(
        cmd,
        shell=True,
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    chunks = []
    assert proc.stdout is not None
    for line in proc.stdout:
        chunks.append(line)
        print(line, end="", flush=True)
        if time.time() - t0 > timeout:
            proc.kill()
            raise TimeoutError(f"Command timed out after {timeout}s: {cmd}")
    proc.wait()
    dt = round(time.time() - t0, 2)
    out = "".join(chunks)
    if log_name:
        (RES / log_name).write_text(out, encoding="utf-8")
    if check and proc.returncode != 0:
        raise RuntimeError(f"Command failed (rc={proc.returncode}): {cmd}")
    return proc.returncode, out, dt


def main():
    # 0. Extract uploaded bundle
    bundle = Path("/content/hello_os_l4_bundle.tar.gz")
    if not bundle.exists():
        raise FileNotFoundError(f"Missing bundle: {bundle}")
    if WORK.exists():
        shutil.rmtree(WORK)
    WORK.mkdir(parents=True, exist_ok=True)
    with tarfile.open(bundle, "r:gz") as tf:
        tf.extractall(WORK)

    # 1. GPU detection & CUDA L4 (sm_89) execution
    rc_smi, out_smi, _ = run(
        "nvidia-smi --query-gpu=name,driver_version,compute_cap,memory.total --format=csv",
        log_name="nvidia_smi.txt",
        check=False,
    )
    arch = "sm_89"
    for line in out_smi.splitlines()[1:]:
        parts = [p.strip() for p in line.split(",")]
        if len(parts) >= 3 and "." in parts[2]:
            major, minor = parts[2].split(".", 1)
            arch = f"sm_{major}{minor}"
            break
    summary["gpu_info"] = out_smi.strip()
    summary["cuda_arch"] = arch

    rc_sim, out_sim, dt_sim = run(
        f"nvcc -O3 -arch={arch} cuda/sim_hello_l4.cu -o /content/results/sim_hello_l4 && /content/results/sim_hello_l4",
        cwd=WORK,
        log_name="sim_hello_l4.log",
        check=True,
    )
    summary["stages"]["cuda_sim_hello_l4"] = {
        "status": "PASS" if ("errors=0 -> PASS" in out_sim and "FAIL" not in out_sim) else "FAIL",
        "elapsed_s": dt_sim,
        "output": out_sim.strip(),
    }

    rc_ashta, out_ashta, dt_ashta = run(
        f"nvcc -O3 -std=c++17 -arch={arch} cuda/hello_ashta_kernel.cu -o /content/results/hello_ashta_kernel && /content/results/hello_ashta_kernel",
        cwd=WORK,
        log_name="hello_ashta_kernel.log",
        check=True,
    )
    summary["stages"]["cuda_hello_ashta_kernel"] = {
        "status": "PASS" if "HELLO_ASHTA_KERNEL_OK" in out_ashta else "FAIL",
        "elapsed_s": dt_ashta,
        "output": out_ashta.strip(),
    }

    # 2. Golden RTL simulation (iverilog) + Yosys install
    run(
        "apt-get -qq update && DEBIAN_FRONTEND=noninteractive apt-get -qq install -y iverilog yosys",
        log_name="apt_eda_install.log",
        check=True,
        timeout=180,
    )
    _, out_fpga, dt_fpga = run(
        "iverilog -g2005 -s top_tb -o /tmp/top_tb fpga/ahb_lite_bridge_108k.v fpga/uart_tx.v fpga/uart_rx.v uram/hilbert_swizzle.v uram/uram_banked_sram.v uram/gpu_simd_core.v uram/hello_uram_tile.v uram/hilbert_8x8.v uram/q4_router.v uram/uram_treeseracto_108k.v fpga/hello_soc.v fpga/top_tb.v && vvp /tmp/top_tb",
        cwd=WORK,
        log_name="fpga_v2_sim.log",
        check=True,
    )
    summary["stages"]["fpga_v2_rtl_sim"] = {
        "status": "PASS" if "RESULT pass=21 fail=0" in out_fpga else "FAIL",
        "elapsed_s": dt_fpga,
    }

    _, out_hk1, dt_hk1 = run(
        "make -C hk1 parity",
        cwd=WORK,
        log_name="hk1_parity_sim.log",
        check=True,
    )
    summary["stages"]["hk1_parity"] = {
        "status": "PASS" if ("RESULT: PASS (6667 checks)" in out_hk1 and "PARITY: PASS" in out_hk1) else "FAIL",
        "elapsed_s": dt_hk1,
    }

    # 3. Clone OpenROAD-flow-scripts (ASAP7 7nm PDK + Liberty files)
    orfs = Path("/content/ORFS")
    if not orfs.exists():
        run(
            "git clone --depth 1 https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git /content/ORFS",
            log_name="orfs_clone.log",
            check=True,
            timeout=240,
        )

    # Place hello_soc v2 into ORFS design tree
    src_dir = orfs / "flow/designs/src/hello_soc"
    cfg_dir = orfs / "flow/designs/asap7/hello_soc"
    src_dir.mkdir(parents=True, exist_ok=True)
    cfg_dir.mkdir(parents=True, exist_ok=True)
    for fn in ["uart_tx.v", "uart_rx.v", "hello_soc.v"]:
        shutil.copy2(WORK / "fpga" / fn, src_dir / fn)
    for fn in ["hilbert_swizzle.v", "uram_banked_sram.v", "gpu_simd_core.v", "hello_uram_tile.v", "hilbert_8x8.v", "q4_router.v", "uram_treeseracto_108k.v"]:
        shutil.copy2(WORK / "uram" / fn, src_dir / fn)
    for fn in ["config.mk", "constraint.sdc"]:
        shutil.copy2(WORK / "asap7" / fn, cfg_dir / fn)

    # Decompress ASAP7 RVT TT NLDM Liberty files for Yosys standard-cell tech mapping
    lib_out_dir = Path("/content/asap7_libs")
    lib_out_dir.mkdir(exist_ok=True)
    lib_patterns = [
        str(orfs / "flow/platforms/asap7/lib/NLDM/asap7sc7p5t_*_RVT_TT_nldm_*.lib.gz"),
        str(orfs / "flow/platforms/asap7/lib/CCS/asap7sc7p5t_*_RVT_TT_ccs_*.lib.gz"),
    ]
    gz_libs = sorted(glob.glob(lib_patterns[0]))
    if not gz_libs:
        gz_libs = sorted(glob.glob(lib_patterns[1]))
    # Also check uncompressed .lib
    raw_libs = sorted(glob.glob(str(orfs / "flow/platforms/asap7/lib/**/asap7sc7p5t_*_RVT_TT*.lib"), recursive=True))

    asap7_libs = []
    for gz in gz_libs:
        dest = lib_out_dir / Path(gz).name[:-3]
        with gzip.open(gz, "rb") as fin, open(dest, "wb") as fout:
            shutil.copyfileobj(fin, fout)
        asap7_libs.append(str(dest))
    for rl in raw_libs:
        if rl not in asap7_libs:
            asap7_libs.append(rl)

    # Combine ASAP7 Liberty libs or pass multiple -liberty flags (Yosys dfflibmap + abc support multiple -liberty)
    lib_flags = " ".join(f"-liberty {p}" for p in asap7_libs)
    summary["asap7_liberty_count"] = len(asap7_libs)

    # 3a. Synthesize hello_soc v2 to ASAP7 7nm standard cells (2000 ps = 500 MHz)
    if asap7_libs:
        yosys_hello = f"""
read_verilog -DURAM_TS_SLOTS=4 {WORK}/fpga/uart_tx.v {WORK}/fpga/uart_rx.v {WORK}/uram/hilbert_swizzle.v {WORK}/uram/uram_banked_sram.v {WORK}/uram/gpu_simd_core.v {WORK}/uram/hello_uram_tile.v {WORK}/uram/hilbert_8x8.v {WORK}/uram/q4_router.v {WORK}/uram/uram_treeseracto_108k.v {WORK}/fpga/hello_soc.v
hierarchy -check -top hello_soc
synth -top hello_soc
dfflibmap {lib_flags}
abc -D 2000 {lib_flags}
clean -purge
stat {lib_flags}
write_verilog -noattr /content/results/hello_soc_asap7_netlist.v
write_json /content/results/hello_soc_asap7_netlist.json
"""
    else:
        yosys_hello = f"""
read_verilog -DURAM_TS_SLOTS=4 {WORK}/fpga/uart_tx.v {WORK}/fpga/uart_rx.v {WORK}/uram/hilbert_swizzle.v {WORK}/uram/uram_banked_sram.v {WORK}/uram/gpu_simd_core.v {WORK}/uram/hello_uram_tile.v {WORK}/uram/hilbert_8x8.v {WORK}/uram/q4_router.v {WORK}/uram/uram_treeseracto_108k.v {WORK}/fpga/hello_soc.v
synth -top hello_soc
stat
write_verilog -noattr /content/results/hello_soc_asap7_netlist.v
"""
    (RES / "synth_hello_soc_asap7.ys").write_text(yosys_hello, encoding="utf-8")
    _, out_ys_hello, dt_ys_hello = run(
        "yosys -s /content/results/synth_hello_soc_asap7.ys",
        log_name="yosys_asap7_hello_soc.log",
        check=True,
    )
    summary["stages"]["yosys_asap7_hello_soc"] = {
        "status": "PASS",
        "elapsed_s": dt_ys_hello,
        "liberty_mapped": bool(asap7_libs),
    }

    # 3b. Synthesize hk1_top to ASAP7 7nm standard cells as well
    if asap7_libs:
        yosys_hk1 = f"""
read_verilog {WORK}/hk1/rtl/mod108.v {WORK}/hk1/rtl/hilbert2d.v {WORK}/hk1/rtl/rfc_mac.v {WORK}/hk1/rtl/hk1_top.v
hierarchy -check -top hk1_top
synth -top hk1_top
dfflibmap {lib_flags}
abc -D 2000 {lib_flags}
clean -purge
stat {lib_flags}
write_verilog -noattr /content/results/hk1_top_asap7_netlist.v
"""
    else:
        yosys_hk1 = f"""
read_verilog {WORK}/hk1/rtl/mod108.v {WORK}/hk1/rtl/hilbert2d.v {WORK}/hk1/rtl/rfc_mac.v {WORK}/hk1/rtl/hk1_top.v
synth -top hk1_top
stat
write_verilog -noattr /content/results/hk1_top_asap7_netlist.v
"""
    (RES / "synth_hk1_top_asap7.ys").write_text(yosys_hk1, encoding="utf-8")
    _, out_ys_hk1, dt_ys_hk1 = run(
        "yosys -s /content/results/synth_hk1_top_asap7.ys",
        log_name="yosys_asap7_hk1_top.log",
        check=True,
    )
    summary["stages"]["yosys_asap7_hk1_top"] = {
        "status": "PASS",
        "elapsed_s": dt_ys_hk1,
        "liberty_mapped": bool(asap7_libs),
    }

    # 4. Attempt full OpenROAD ASAP7 P&R -> 6_final.gds + SVG/PNG render via micromamba/conda-forge/litex-hub
    # Keep bounded so it doesn't stall if channel packages conflict.
    rc_or, out_or, dt_or = run(
        r"""
set -e
pip -q install gdstk matplotlib
if ! command -v openroad >/dev/null 2>&1; then
  curl -Ls https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xvj -C /usr/local/bin --strip-components=1 bin/micromamba
  micromamba create -y -p /opt/orfs -c litex-hub -c conda-forge openroad yosys klayout python=3.11
fi
export PATH="/opt/orfs/bin:$PATH"
which openroad yosys klayout
openroad -version
cd /content/ORFS/flow
make DESIGN_CONFIG=./designs/asap7/hello_soc/config.mk \
  OPENROAD_EXE=/opt/orfs/bin/openroad \
  YOSYS_EXE=/opt/orfs/bin/yosys \
  KLAYOUT_CMD=/opt/orfs/bin/klayout
""",
        log_name="openroad_asap7_pnr.log",
        check=False,
        timeout=420,
    )
    gds_path = orfs / "flow/results/asap7/hello_soc/base/6_final.gds"
    if gds_path.exists():
        shutil.copy2(gds_path, RES / "hello_soc_asap7_6_final.gds")
        for rpt in [
            orfs / "flow/reports/asap7/hello_soc/base/6_finish.rpt",
            orfs / "flow/logs/asap7/hello_soc/base/6_report.json",
            orfs / "flow/logs/asap7/hello_soc/base/5_2_route.json",
        ]:
            if rpt.exists():
                shutil.copy2(rpt, RES / rpt.name)
        _, out_svg, _ = run(
            """python3 -c "
import gdstk
lib = gdstk.read_gds('/content/results/hello_soc_asap7_6_final.gds')
top = lib.top_level()[0]
top.write_svg('/content/results/hello_soc_asap7_7nm.svg')
print('GDS_TOP:', top.name, 'BBOX_UM:', top.bounding_box())
" """,
            log_name="gds_render.log",
            check=False,
        )
        summary["stages"]["openroad_asap7_gds"] = {
            "status": "PASS",
            "elapsed_s": dt_or,
            "gds_bytes": gds_path.stat().st_size,
            "render": out_svg.strip(),
        }
    else:
        summary["stages"]["openroad_asap7_gds"] = {
            "status": f"SKIPPED_OR_FAILED_RC_{rc_or}",
            "elapsed_s": dt_or,
            "note": "Check openroad_asap7_pnr.log; ASAP7 Liberty gate-level synthesis succeeded.",
        }

    # 5. Write summary & SHA256SUMS and bundle tarball
    (RES / "l4_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")

    # Compute SHA256 for all result artifacts
    lines = []
    for p in sorted(RES.iterdir()):
        if p.is_file() and p.name != "SHA256SUMS.txt":
            h = hashlib.sha256(p.read_bytes()).hexdigest()
            lines.append(f"{h}  {p.name}")
    (RES / "SHA256SUMS.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")

    out_tar = Path("/content/hello_os_l4_results.tar.gz")
    with tarfile.open(out_tar, "w:gz") as tf:
        for p in sorted(RES.iterdir()):
            if p.is_file() and p.name not in ("sim_hello_l4", "hello_ashta_kernel"):
                tf.add(p, arcname=p.name)

    print("\n=== L4 PIPELINE DONE ===", flush=True)
    print(json.dumps(summary, indent=2), flush=True)
    print(f"Bundle ready: {out_tar} ({out_tar.stat().st_size} bytes)", flush=True)


if __name__ == "__main__":
    main()
