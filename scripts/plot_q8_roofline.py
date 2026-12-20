#!/usr/bin/env python3
"""Genera la curva Roofline (300 DPI) del Super-Treeseracto Q8 rumbo a 1.048 PetaOPS @ 2 GHz."""
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt

plt.rcParams.update({
    "figure.facecolor": "#0B1020",
    "axes.facecolor": "#121A30",
    "axes.edgecolor": "#334155",
    "axes.labelcolor": "#E2E8F0",
    "xtick.color": "#CBD5E1",
    "ytick.color": "#CBD5E1",
    "text.color": "#F8FAFC",
    "grid.color": "#26334D",
    "font.size": 10,
})

ai = np.logspace(-1, 3, 500)  # Arithmetic Intensity (ops / Byte)

# @ 2.0 GHz INT8/FP8 dense:
# 1 Tile (16 vertices x 8x8): Peak = 4.096 TOPS, BW(128b/bank) = 512 GB/s
# 64 Tiles (1 Chiplet):       Peak = 262.144 TOPS, BW(128b/bank) = 32.768 TB/s
# 256 Tiles (Q8 Super):       Peak = 1048.576 TOPS (1.048 PetaOPS)
#   - 32-bit/bank  -> BW = 32.768 TB/s  (Ridge Point = 32 ops/Byte)
#   - 128-bit/bank -> BW = 131.072 TB/s (Ridge Point = 8 ops/Byte)

roof_tile   = np.minimum(4.096,    0.512 * ai)
roof_chip   = np.minimum(262.144,  32.768 * ai)
roof_q8_32  = np.minimum(1048.576, 32.768 * ai)
roof_q8_128 = np.minimum(1048.576, 131.072 * ai)

fig, ax = plt.subplots(figsize=(10.5, 6.0), dpi=300)

ax.loglog(ai, roof_q8_128, color="#38BDF8", lw=2.8, label="Q8 Super-Treeseracto (256 tiles, 128b/banco: 131 TB/s, 1.048 PetaOPS)")
ax.loglog(ai, roof_q8_32,  color="#F59E0B", lw=2.2, ls="--", label="Q8 Super-Treeseracto (256 tiles, 32b/banco: 32.8 TB/s, 1.048 PetaOPS)")
ax.loglog(ai, roof_chip,   color="#A78BFA", lw=2.0, label="1 Chiplet (64 tiles, 128b/banco: 32.8 TB/s, 262 TOPS)")
ax.loglog(ai, roof_tile,   color="#34D399", lw=2.0, label="1 Tile Treeseracto (16 vértices, 108 KiB URAM: 4.1 TOPS)")

# Línea de 1 PetaOPS
ax.axhline(1000.0, color="#F43F5E", lw=1.3, ls=":", alpha=0.9)
ax.text(0.12, 1180.0, "Umbral 1.0 PetaOPS (1,000 TOPS)", color="#FDA4AF", fontsize=9.5, fontweight="bold")

# Ridge points y cargas reales
ax.scatter([8.0, 32.0], [1048.576, 1048.576], color=["#38BDF8", "#F59E0B"], s=55, zorder=5)
ax.annotate("Ridge 128b: 8 ops/B\n(GEMM 8x8 INT8 saturado)", xy=(8.0, 1048.576), xytext=(1.2, 2200.0),
            color="#BAE6FD", fontsize=8.8, arrowprops=dict(arrowstyle="->", color="#38BDF8", lw=1.2))
ax.annotate("Ridge 32b: 32 ops/B", xy=(32.0, 1048.576), xytext=(65.0, 1800.0),
            color="#FDE68A", fontsize=8.8, arrowprops=dict(arrowstyle="->", color="#F59E0B", lw=1.2))

# Zona operativa de GEMM 8x8 y 16x16 INT8
ax.axvspan(4.0, 64.0, color="#38BDF8", alpha=0.07)
ax.text(6.0, 0.28, "Zona GEMM / Atención INT8\n(4 a 64 ops/Byte)", color="#94A3B8", fontsize=8.8)

ax.set_xlim(0.1, 1000)
ax.set_ylim(0.15, 4500)
ax.set_xlabel("Intensidad Aritmética (ops / Byte de URAM)", fontweight="bold")
ax.set_ylabel("Rendimiento Sostenido (TOPS INT8/FP8 @ 2.0 GHz)", fontweight="bold")
ax.set_title("Hello OS — Curva Roofline del Super-Treeseracto Q8 (256 Tiles × 108 KiB = 27.6 MiB On-Chip)",
             fontsize=12, fontweight="bold", pad=12)
ax.grid(True, which="both", ls="--", alpha=0.35)
ax.legend(loc="lower right", frameon=True, facecolor="#0F172A", edgecolor="#334155", fontsize=8.5)

plt.tight_layout()
out_path = Path("artifacts/local/hello_os_q8_petaops_roofline.png")
out_path.parent.mkdir(parents=True, exist_ok=True)
plt.savefig(out_path, dpi=300)
print(f"Saved {out_path}")
