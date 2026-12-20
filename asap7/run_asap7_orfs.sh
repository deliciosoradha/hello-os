#!/usr/bin/env bash
# Ejecuta el flujo completo RTL -> GDSII (7 nm ASAP7) con OpenROAD-flow-scripts (Docker o local)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ORFS_DIR="${ORFS_DIR:-$HOME/OpenROAD-flow-scripts}"

if [ ! -d "$ORFS_DIR" ]; then
  git clone --depth 1 --recursive https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git "$ORFS_DIR"
fi

mkdir -p "$ORFS_DIR/flow/designs/src/hello_soc"
mkdir -p "$ORFS_DIR/flow/designs/asap7/hello_soc"

cp "$ROOT_DIR/fpga/uart_tx.v" "$ROOT_DIR/fpga/uart_rx.v" "$ROOT_DIR/fpga/hello_soc.v" \
   "$ROOT_DIR/uram/hilbert_swizzle.v" "$ROOT_DIR/uram/uram_banked_sram.v" \
   "$ROOT_DIR/uram/gpu_simd_core.v" "$ROOT_DIR/uram/hello_uram_tile.v" \
   "$ROOT_DIR/uram/hilbert_8x8.v" "$ROOT_DIR/uram/q4_router.v" \
   "$ROOT_DIR/uram/uram_treeseracto_108k.v" \
   "$ORFS_DIR/flow/designs/src/hello_soc/"
cp "$SCRIPT_DIR/config.mk" "$SCRIPT_DIR/constraint.sdc" \
   "$ORFS_DIR/flow/designs/asap7/hello_soc/"

if command -v docker >/dev/null 2>&1; then
  echo ">>> Ejecutando ORFS ASAP7 en contenedor oficial openroad/orfs..."
  docker run --rm -u "$(id -u):$(id -g)" \
    -v "$ORFS_DIR/flow:/OpenROAD-flow-scripts/flow" \
    openroad/orfs:latest \
    bash -c "cd /OpenROAD-flow-scripts/flow && make DESIGN_CONFIG=./designs/asap7/hello_soc/config.mk"
else
  echo ">>> Ejecutando ORFS ASAP7 en instalación local..."
  make -C "$ORFS_DIR/flow" DESIGN_CONFIG=./designs/asap7/hello_soc/config.mk
fi

echo ">>> GDSII 7 nm generado:"
ls -lh "$ORFS_DIR/flow/results/asap7/hello_soc/base/6_final.gds"
echo ">>> Reporte de área y timing:"
cat "$ORFS_DIR/flow/reports/asap7/hello_soc/base/6_finish.rpt" | head -n 60 || true
