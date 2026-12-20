#!/usr/bin/env bash
# Ejecuta el flujo completo RTL -> GDSII en 2 nm GAAFET + BSPDN (GT2N) con openroad/orfs:latest
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/artifacts/gt2n}"
mkdir -p "$OUT_DIR/hello_soc/reports" "$OUT_DIR/hk1_top/reports"

docker run --rm \
  -v "$ROOT_DIR:/work:ro" \
  -v "$OUT_DIR:/out" \
  openroad/orfs:latest \
  bash -c '
set -euo pipefail
cd /OpenROAD-flow-scripts/flow
sed -i "/gui::show/d" scripts/final_outputs.tcl

run_gt2n() {
  local name="$1"
  local cfg="$2"
  echo "========================================================"
  echo ">>> GT2N 2nm GAAFET+BSPDN RTL -> GDSII: $name"
  echo "========================================================"
  make DESIGN_CONFIG="$cfg" 2>&1 | tee "/out/${name}/orfs_build.log"
  cp -a "results/gt2n/${name}/base/6_final.gds" "/out/${name}/"
  cp -a "results/gt2n/${name}/base/6_final.def" "/out/${name}/" 2>/dev/null || true
  cp -a "results/gt2n/${name}/base/6_final.v" "/out/${name}/" 2>/dev/null || true
  cp -a "results/gt2n/${name}/base/6_final.spef" "/out/${name}/" 2>/dev/null || true
  cp -a "results/gt2n/${name}/base/6_final.sdc" "/out/${name}/" 2>/dev/null || true
  cp -a "reports/gt2n/${name}/base/." "/out/${name}/reports/" 2>/dev/null || true
  cp -a "logs/gt2n/${name}/base/6_report.json" "/out/${name}/" 2>/dev/null || true
  cp -a "logs/gt2n/${name}/base/5_2_route.json" "/out/${name}/" 2>/dev/null || true
  cp -a "logs/gt2n/${name}/base/6_report.log" "/out/${name}/" 2>/dev/null || true
  ls -lh "/out/${name}/6_final.gds"
}

mkdir -p designs/src/hello_soc designs/gt2n/hello_soc
cp /work/fpga/uart_tx.v /work/fpga/uart_rx.v /work/fpga/hello_soc.v designs/src/hello_soc/
cp /work/uram/hilbert_swizzle.v /work/uram/uram_banked_sram.v \
   /work/uram/gpu_simd_core.v /work/uram/hello_uram_tile.v \
   /work/uram/hilbert_8x8.v /work/uram/q4_router.v \
   /work/uram/uram_treeseracto_108k.v designs/src/hello_soc/
cp /work/gt2n/config.mk /work/gt2n/constraint.sdc designs/gt2n/hello_soc/
run_gt2n hello_soc ./designs/gt2n/hello_soc/config.mk

mkdir -p designs/src/hk1_top designs/gt2n/hk1_top
cp /work/hk1/rtl/mod108.v /work/hk1/rtl/hilbert2d.v /work/hk1/rtl/rfc_mac.v /work/hk1/rtl/hk1_top.v designs/src/hk1_top/
cp /work/gt2n/config_hk1.mk designs/gt2n/hk1_top/config.mk
cp /work/gt2n/constraint_hk1.sdc designs/gt2n/hk1_top/constraint.sdc
run_gt2n hk1_top ./designs/gt2n/hk1_top/config.mk
'
