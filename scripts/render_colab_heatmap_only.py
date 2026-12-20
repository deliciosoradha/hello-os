#!/usr/bin/env python3
"""Render only the Meru/Hilbert panel using AGY's pre-staged Colab runtime."""
from pathlib import Path
import json
import render_colab_maps as maps

WORK_DIR = Path("/content/hello_os_colab")
OUT_DIR = Path("/content/hello_os_colab_out")
OUT_DIR.mkdir(parents=True, exist_ok=True)
maps._ensure_deps()
output = OUT_DIR / "hello_os_meru_hilbert_colab_heatmap.png"
summary = maps.render_colab_meru_heatmap(WORK_DIR, output)
print(json.dumps({
    "status": "COLAB_HEATMAP_OK",
    "output": str(output),
    "bytes": output.stat().st_size,
    "sha256": maps.sha256_file(output),
    "summary": summary,
}, indent=2))
