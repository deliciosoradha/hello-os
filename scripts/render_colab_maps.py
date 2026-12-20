#!/usr/bin/env python3
"""Generate publication-grade 7nm (ASAP7) vs 2nm (GT2N) GDSII comparative die maps
and Meru-Pingala/Hilbert-2D qubit defect heatmaps inside Google Colab (or locally).

Reads real OpenROAD `6_final.gds`, `6_report.json`, and `5_2_route.json` artifacts
using `gdstk` + `matplotlib` + `numpy`, renders true-to-scale die comparisons at
matched micrometer axes, and emits a SHA-256-verified execution manifest.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import subprocess
import sys
import time
from pathlib import Path
from typing import Any


def _ensure_deps() -> None:
    """Install gdstk if missing (e.g., fresh Google Colab CPU/GPU runtime)."""
    try:
        import gdstk  # noqa: F401
    except ImportError:
        subprocess.check_call([sys.executable, "-m", "pip", "install", "-q", "gdstk"])


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load_json_optional(path: Path) -> dict[str, Any]:
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return {}


def rasterize_gds_density(gds_path: Path, grid_res: int = 512) -> dict[str, Any]:
    """Flatten GDSII polygons into a multi-channel physical density map + exact bbox."""
    import gdstk
    import numpy as np

    lib = gdstk.read_gds(str(gds_path))
    top_cells = lib.top_level()
    if not top_cells:
        raise RuntimeError(f"No top-level cell in {gds_path}")
    top = top_cells[0]
    bbox = top.bounding_box()
    if bbox is None:
        raise RuntimeError(f"Empty bounding box in {gds_path}")

    (x0, y0), (x1, y1) = bbox
    w_um = float(x1 - x0)
    h_um = float(y1 - y0)

    # Flatten a copy to retrieve world-space polygons per GDS layer
    flat = top.copy(top.name + "_flat").flatten()
    polys = flat.polygons
    paths = flat.paths

    layer_counts: dict[int, int] = {}
    layer_grids: dict[int, np.ndarray] = {}

    def _accumulate_bbox(layer: int, bx0: float, by0: float, bx1: float, by1: float) -> None:
        bw = bx1 - bx0
        bh = by1 - by0
        # Skip full-die prBoundary/well blankets so active cells and routing stay visible
        if bw >= 0.90 * w_um and bh >= 0.90 * h_um:
            return
        layer_counts[layer] = layer_counts.get(layer, 0) + 1
        g = layer_grids.get(layer)
        if g is None:
            g = np.zeros((grid_res, grid_res), dtype=np.float32)
            layer_grids[layer] = g
        ix0 = max(0, min(grid_res - 1, int(((bx0 - x0) / max(w_um, 1e-9)) * grid_res)))
        ix1 = max(ix0 + 1, min(grid_res, int(((bx1 - x0) / max(w_um, 1e-9)) * grid_res) + 1))
        iy0 = max(0, min(grid_res - 1, int(((by0 - y0) / max(h_um, 1e-9)) * grid_res)))
        iy1 = max(iy0 + 1, min(grid_res, int(((by1 - y0) / max(h_um, 1e-9)) * grid_res) + 1))
        g[iy0:iy1, ix0:ix1] += 1.0

    for p in polys:
        pb = p.bounding_box()
        if pb is not None:
            _accumulate_bbox(int(p.layer), pb[0][0], pb[0][1], pb[1][0], pb[1][1])
    for pt in paths:
        for p in pt.to_polygons():
            pb = p.bounding_box()
            if pb is not None:
                _accumulate_bbox(int(p.layer), pb[0][0], pb[0][1], pb[1][0], pb[1][1])

    # Composite layers into an RGB physical die image (lower dense layers -> cool, upper routes -> warm)
    rgb = np.zeros((grid_res, grid_res, 3), dtype=np.float32)
    rgb[:, :, 0] = 0.03
    rgb[:, :, 1] = 0.05
    rgb[:, :, 2] = 0.09

    palette = [
        (0.14, 0.72, 0.92),  # cyan
        (0.20, 0.82, 0.60),  # emerald
        (0.98, 0.75, 0.14),  # amber
        (0.96, 0.45, 0.71),  # pink
        (0.65, 0.55, 0.98),  # violet
        (0.97, 0.44, 0.44),  # coral
        (0.38, 0.65, 0.98),  # blue
        (0.98, 0.57, 0.24),  # orange
    ]
    sorted_layers = [lay for lay, _ in sorted(layer_counts.items(), key=lambda kv: (-kv[1], kv[0]))]
    for idx, lay in enumerate(sorted_layers):
        g = layer_grids[lay]
        mx = float(np.percentile(g[g > 0], 98)) if np.any(g > 0) else 1.0
        norm = np.clip(g / max(mx, 1.0), 0.0, 1.0)
        alpha = np.clip(norm * 0.55, 0.0, 0.75)
        col = palette[idx % len(palette)]
        for c in range(3):
            rgb[:, :, c] = rgb[:, :, c] * (1.0 - alpha) + col[c] * alpha

    return {
        "top_cell": top.name,
        "w_um": round(w_um, 4),
        "h_um": round(h_um, 4),
        "area_bbox_um2": round(w_um * h_um, 4),
        "polygon_count": len(polys),
        "path_count": len(paths),
        "active_layers": len(sorted_layers),
        "gds_sha256": sha256_file(gds_path),
        "gds_bytes": gds_path.stat().st_size,
        "rgb": np.clip(rgb, 0.0, 1.0),
    }


def extract_summary_metrics(design_dir: Path) -> dict[str, Any]:
    rep = load_json_optional(design_dir / "6_report.json")
    rt = load_json_optional(design_dir / "5_2_route.json")
    fmax_hz = float(rep.get("finish__timing__fmax", 0.0))
    die_area = float(rep.get("finish__design__die__area", 0.0))
    core_area = float(rep.get("finish__design__core__area", 0.0))
    pwr_w = float(rep.get("finish__power__total", 0.0))
    leak_w = float(rep.get("finish__power__leakage__total", 0.0))
    drc = int(rt.get("detailedroute__route__drc_errors", -1)) if rt else -1
    wl = float(rt.get("detailedroute__route__wirelength", 0.0)) if rt else 0.0
    vias = int(rt.get("detailedroute__route__vias", 0)) if rt else 0
    wns = float(rep.get("finish__timing__setup__ws", 0.0))
    tns = float(rep.get("finish__timing__setup__tns", 0.0))
    return {
        "fmax_ghz": round(fmax_hz / 1e9, 4),
        "die_area_um2": round(die_area, 3),
        "core_area_um2": round(core_area, 3),
        "power_uw": round(pwr_w * 1e6, 2),
        "leakage_uw": round(leak_w * 1e6, 3),
        "setup_wns_ps": round(wns, 2),
        "setup_tns_ps": round(tns, 2),
        "drc_errors": drc,
        "wirelength_um": round(wl, 1),
        "vias": vias,
    }


def render_2x2_silicon_comparison(work_dir: Path, out_png: Path) -> dict[str, Any]:
    """Render true-to-scale 7nm (ASAP7) vs 2nm (GT2N) 2x2 comparative die map."""
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Rectangle

    specs = [
        ("hello_soc — 7 nm FinFET (ASAP7)", work_dir / "artifacts/asap7/hello_soc", 0, 0),
        ("hello_soc — 2 nm GAAFET + BSPDN (GT2N)", work_dir / "artifacts/gt2n/hello_soc", 0, 1),
        ("hk1_top — 7 nm FinFET (ASAP7)", work_dir / "artifacts/asap7/hk1_top", 1, 0),
        ("hk1_top — 2 nm GAAFET + BSPDN (GT2N)", work_dir / "artifacts/gt2n/hk1_top", 1, 1),
    ]

    parsed: list[tuple[str, Path, int, int, dict[str, Any], dict[str, Any]]] = []
    for title, ddir, r, c in specs:
        gds = ddir / "6_final.gds"
        if not gds.exists():
            raise FileNotFoundError(f"Missing GDSII file: {gds}")
        geom = rasterize_gds_density(gds, grid_res=512)
        met = extract_summary_metrics(ddir)
        parsed.append((title, ddir, r, c, geom, met))

    # Match micrometer axes per row so physical shrink from 7nm -> 2nm is visually true-to-scale
    row_max_span = {
        0: max(p[4]["w_um"] for p in parsed if p[2] == 0) * 1.08,
        1: max(p[4]["w_um"] for p in parsed if p[2] == 1) * 1.08,
    }

    fig, axes = plt.subplots(2, 2, figsize=(15, 15.6), facecolor="#080c16")
    fig.suptitle(
        "Hello OS v2 & HK-1 — True-to-Scale 7 nm (ASAP7) vs 2 nm GAAFET+BSPDN (GT2N) GDSII Die Maps",
        color="#f1f5f9",
        fontsize=17,
        fontweight="bold",
        y=0.975,
    )
    fig.text(
        0.5,
        0.947,
        "Rendered directly from OpenROAD 6_final.gds in Google Colab via gdstk + matplotlib  |  Matched micrometer axes per design row",
        color="#94a3b8",
        fontsize=11,
        ha="center",
    )

    manifest_entries: dict[str, Any] = {}
    for title, ddir, r, c, geom, met in parsed:
        ax = axes[r, c]
        ax.set_facecolor("#0b1120")
        span = row_max_span[r]
        w_um, h_um = geom["w_um"], geom["h_um"]
        # Center the die inside the shared row micrometer canvas
        ox = (span - w_um) / 2.0
        oy = (span - h_um) / 2.0
        ax.imshow(
            geom["rgb"],
            origin="lower",
            extent=[ox, ox + w_um, oy, oy + h_um],
            interpolation="nearest",
        )
        ax.add_patch(Rectangle((ox, oy), w_um, h_um, fill=False, edgecolor="#e2e8f0", linewidth=1.6))
        ax.set_xlim(0, span)
        ax.set_ylim(0, span)
        ax.set_aspect("equal")
        ax.set_xlabel("X (um)", color="#cbd5e1", fontsize=10)
        ax.set_ylabel("Y (um)", color="#cbd5e1", fontsize=10)
        ax.tick_params(colors="#94a3b8", labelsize=9)
        for sp in ax.spines.values():
            sp.set_color("#334155")

        subtitle = (
            f"Fmax: {met['fmax_ghz']:.3f} GHz  |  Die: {met['die_area_um2']:.1f} um2 ({w_um:.1f}x{h_um:.1f} um)\n"
            f"Power: {met['power_uw']:.1f} uW  |  WL: {met['wirelength_um']:.0f} um  |  Vias: {met['vias']:,}  |  DRC: {met['drc_errors']}"
        )
        ax.set_title(f"{title}\n{subtitle}", color="#f8fafc", fontsize=11, pad=10)

        key = f"{ddir.parent.name}_{ddir.name}"
        manifest_entries[key] = {
            "gds_sha256": geom["gds_sha256"],
            "gds_bytes": geom["gds_bytes"],
            "top_cell": geom["top_cell"],
            "bbox_um": [w_um, h_um],
            "polygon_count": geom["polygon_count"],
            "active_layers": geom["active_layers"],
            "metrics": met,
        }

    plt.tight_layout(rect=[0.01, 0.02, 0.99, 0.935])
    out_png.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_png, dpi=180, facecolor=fig.get_facecolor())
    plt.close(fig)
    return manifest_entries


def render_colab_meru_heatmap(work_dir: Path, out_png: Path) -> dict[str, Any]:
    """Render 3-panel matplotlib Meru-Pingala + HK-1 Hilbert-2D qubit heatmap in Colab."""
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    import numpy as np

    sys.path.insert(0, str(work_dir / "cudaq"))
    import meru_hilbert_quantum as mhq

    order = 4
    side = 1 << order
    heat = mhq.build_2d_defect_heatmap(side, base_gamma=0.015, hotspot_gamma=0.090)
    locs = [mhq.analyze_2d_qubit_locality(o) for o in (2, 3, 4)]
    caps = [mhq.estimate_physical_qubit_capacity(p) for p in mhq.DEFAULT_PROFILES]

    fig = plt.figure(figsize=(16.5, 5.8), facecolor="#080c16")
    fig.suptitle(
        "Meru-Pingala + HK-1 Hilbert-2D Qubit Defect Heatmap, Locality Trade-offs & GPU Capacity (Colab Map)",
        color="#f1f5f9",
        fontsize=14,
        fontweight="bold",
        y=0.98,
    )

    # Panel 1: 2D Defect Heatmap + HK-1 Hilbert-2D Path
    ax1 = fig.add_subplot(1, 3, 1, facecolor="#0b1120")
    im = ax1.imshow(heat, cmap="magma", origin="lower", interpolation="nearest")
    pts = [mhq.hilbert_d2xy(d, order=order) for d in range(side * side)]
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    ax1.plot(xs, ys, color="#38bdf8", linewidth=1.35, alpha=0.92)
    ax1.set_title("16x16 Physical Qubit T1/TLS Heatmap\n+ HK-1 Hilbert-2D Traversal", color="#f8fafc", fontsize=11)
    ax1.set_xlabel("Chip X", color="#cbd5e1")
    ax1.set_ylabel("Chip Y", color="#cbd5e1")
    ax1.tick_params(colors="#94a3b8")
    cb = fig.colorbar(im, ax=ax1, fraction=0.046, pad=0.04)
    cb.set_label("Damping gamma", color="#cbd5e1", fontsize=9)
    cb.ax.yaxis.set_tick_params(color="#94a3b8", labelcolor="#94a3b8")

    # Panel 2: Locality Metrics (Hotspot 1D segments vs Median Stride)
    ax2 = fig.add_subplot(1, 3, 2, facecolor="#0b1120")
    labels = [f"{m.grid_side}x{m.grid_side}\n({m.n_qubits}q)" for m in locs]
    x_pos = np.arange(len(labels))
    w = 0.20
    ax2.bar(x_pos - 1.5 * w, [m.row_major_median_stride for m in locs], w, label="Row-Major Med. Stride", color="#f87171")
    ax2.bar(x_pos - 0.5 * w, [m.hilbert_median_stride for m in locs], w, label="Hilbert-2D Med. Stride", color="#38bdf8")
    ax2.bar(x_pos + 0.5 * w, [m.row_major_hotspot_segments for m in locs], w, label="Row-Major Hotspot Segs", color="#fbbf24")
    ax2.bar(x_pos + 1.5 * w, [m.hilbert_hotspot_segments for m in locs], w, label="Hilbert-2D Hotspot Segs", color="#34d399")
    ax2.set_xticks(x_pos)
    ax2.set_xticklabels(labels, color="#cbd5e1")
    ax2.set_ylabel("Stride / 1D Segments (lower = better)", color="#cbd5e1")
    ax2.set_title("2D Spatial Locality: Row-Major vs HK-1 Hilbert-2D\n(Median Stride & 2D Hotspot SRAM Segments)", color="#f8fafc", fontsize=11)
    ax2.tick_params(colors="#94a3b8")
    ax2.grid(axis="y", color="#1e293b", linestyle="--", alpha=0.6)
    ax2.legend(facecolor="#0f172a", edgecolor="#334155", labelcolor="#e2e8f0", fontsize=8.5, loc="upper left")
    for sp in ax2.spines.values():
        sp.set_color("#334155")

    # Panel 3: Honest Qubit Capacity across Simulation Regimes (log scale)
    ax3 = fig.add_subplot(1, 3, 3, facecolor="#0b1120")
    hw_labels = ["T4\n16 GB", "L4\n24 GB", "H100\n80 GB", "8x H100\n640 GB"]
    xh = np.arange(len(hw_labels))
    w3 = 0.19
    ax3.bar(xh - 1.5 * w3, [c["lane_exact_noisy_density_matrix_c64_qubits"] for c in caps], w3, label="Density Matrix (4^n)", color="#f472b6")
    ax3.bar(xh - 0.5 * w3, [c["lane_exact_statevector_c64_qubits"] for c in caps], w3, label="Statevector c64 (2^n)", color="#fb923c")
    ax3.bar(xh + 0.5 * w3, [c["lane_meru_excitation_conserving_c64"]["k_le_4_qubits"] for c in caps], w3, label="Meru Sector k<=4", color="#38bdf8")
    ax3.bar(xh + 1.5 * w3, [c["lane_clifford_stabilizer_qec_qubits"] for c in caps], w3, label="Clifford QEC (n^2)", color="#34d399")
    ax3.set_yscale("log")
    ax3.set_xticks(xh)
    ax3.set_xticklabels(hw_labels, color="#cbd5e1")
    ax3.set_ylabel("Physical Qubits (log10 scale)", color="#cbd5e1")
    ax3.set_title("VRAM-Bounded Physical Qubit Limits (85% VRAM)\nExponential 2^n/4^n Wall vs Structured Regimes", color="#f8fafc", fontsize=11)
    ax3.tick_params(colors="#94a3b8")
    ax3.grid(axis="y", color="#1e293b", linestyle="--", alpha=0.6)
    ax3.legend(facecolor="#0f172a", edgecolor="#334155", labelcolor="#e2e8f0", fontsize=8.5, loc="upper left")
    for sp in ax3.spines.values():
        sp.set_color("#334155")

    plt.tight_layout(rect=[0.01, 0.02, 0.99, 0.92])
    out_png.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_png, dpi=180, facecolor=fig.get_facecolor())
    plt.close(fig)
    return {
        "grid_side": side,
        "locality_16x16": {
            "hilbert_median_stride": locs[-1].hilbert_median_stride,
            "row_major_median_stride": locs[-1].row_major_median_stride,
            "hilbert_hotspot_segments": locs[-1].hilbert_hotspot_segments,
            "row_major_hotspot_segments": locs[-1].row_major_hotspot_segments,
        },
    }


def _maybe_extract_bundle(bundle_path: Path, work_dir: Path) -> None:
    """Extract uploaded tarball into work_dir when running inside Colab."""
    import tarfile

    if bundle_path.exists():
        work_dir.mkdir(parents=True, exist_ok=True)
        with tarfile.open(bundle_path, "r:gz") as tf:
            tf.extractall(work_dir)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bundle", type=Path, default=Path("/content/hello_os_colab_bundle.tar.gz"))
    parser.add_argument("--work-dir", type=Path, default=Path("/content/hello_os_colab"))
    parser.add_argument("--out-dir", type=Path, default=Path("/content/hello_os_colab_out"))
    args, _ = parser.parse_known_args()

    _maybe_extract_bundle(args.bundle, args.work_dir)
    _ensure_deps()
    import gdstk
    import matplotlib
    import numpy as np

    args.out_dir.mkdir(parents=True, exist_ok=True)
    silicon_png = args.out_dir / "hello_os_7nm_vs_2nm_colab_map.png"
    heatmap_png = args.out_dir / "hello_os_meru_hilbert_colab_heatmap.png"

    silicon_entries = render_2x2_silicon_comparison(args.work_dir, silicon_png)
    meru_info = render_colab_meru_heatmap(args.work_dir, heatmap_png)

    manifest = {
        "schema": "hello-os.colab-map-manifest.v1",
        "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "runtime": {
            "hostname": platform.node(),
            "platform": platform.platform(),
            "python": sys.version.split()[0],
            "gdstk": gdstk.__version__,
            "matplotlib": matplotlib.__version__,
            "numpy": np.__version__,
            "is_google_colab": bool(os.environ.get("COLAB_RELEASE_TAG") or Path("/content").exists()),
            "colab_release_tag": os.environ.get("COLAB_RELEASE_TAG", ""),
        },
        "silicon_gds_verified": silicon_entries,
        "meru_hilbert_summary": meru_info,
        "outputs": {
            silicon_png.name: {
                "bytes": silicon_png.stat().st_size,
                "sha256": sha256_file(silicon_png),
            },
            heatmap_png.name: {
                "bytes": heatmap_png.stat().st_size,
                "sha256": sha256_file(heatmap_png),
            },
        },
    }
    manifest_path = args.out_dir / "colab_map_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest, indent=2))
    return 0


if __name__ == "__main__":
    rc = main()
    if rc != 0:
        raise SystemExit(rc)
