#!/usr/bin/env python3
"""Verify downloaded Colab maps against their execution manifest and PNG headers."""
from __future__ import annotations

import hashlib
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "artifacts" / "colab"
MANIFEST = OUT / "colab_map_manifest.json"
EXPECTED_DESIGNS = {
    "asap7_hello_soc",
    "asap7_hk1_top",
    "gt2n_hello_soc",
    "gt2n_hk1_top",
}
EXPECTED_PNGS = {
    "hello_os_7nm_vs_2nm_colab_map.png",
    "hello_os_meru_hilbert_colab_heatmap.png",
}


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def png_size(path: Path) -> tuple[int, int]:
    data = path.read_bytes()[:24]
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a PNG: {path}")
    return struct.unpack(">II", data[16:24])


def main() -> None:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    assert set(manifest["silicon_gds_verified"]) == EXPECTED_DESIGNS
    assert set(manifest["outputs"]) == EXPECTED_PNGS
    assert manifest["meru_hilbert_summary"]["grid_side"] == 16

    for name, expected in manifest["outputs"].items():
        path = OUT / name
        assert path.is_file(), path
        assert path.stat().st_size == expected["bytes"], name
        assert sha256(path) == expected["sha256"], name
        width, height = png_size(path)
        assert width >= 2000 and height >= 900, (name, width, height)
        print(f"PNG_OK {name} {width}x{height} sha256={expected['sha256']}")

    print(f"COLAB_MAP_MANIFEST_OK {MANIFEST}")
    print(f"DESIGNS_OK {','.join(sorted(EXPECTED_DESIGNS))}")


if __name__ == "__main__":
    main()
