#!/usr/bin/env python3
"""Package only the verified inputs needed by render_colab_maps.py in Colab."""
from __future__ import annotations

import hashlib
import json
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUNDLE = Path("/tmp/hello_os_colab_bundle.tar.gz")
MANIFEST = ROOT / "artifacts" / "colab" / "colab_input_manifest.json"
RELATIVE_FILES = [
    "cudaq/meru_hilbert_quantum.py",
    "scripts/render_colab_maps.py",
]
for technology in ("asap7", "gt2n"):
    for design in ("hello_soc", "hk1_top"):
        for artifact in ("6_final.gds", "6_report.json", "5_2_route.json"):
            RELATIVE_FILES.append(f"artifacts/{technology}/{design}/{artifact}")


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> None:
    missing = [name for name in RELATIVE_FILES if not (ROOT / name).is_file()]
    if missing:
        raise SystemExit("Missing required artifacts:\n" + "\n".join(missing))

    entries = {}
    with tarfile.open(BUNDLE, "w:gz") as archive:
        for name in RELATIVE_FILES:
            path = ROOT / name
            archive.add(path, arcname=name)
            entries[name] = {"bytes": path.stat().st_size, "sha256": sha256(path)}

    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps({
        "schema": "hello-os.colab-input-manifest.v1",
        "bundle": str(BUNDLE),
        "bundle_bytes": BUNDLE.stat().st_size,
        "bundle_sha256": sha256(BUNDLE),
        "files": entries,
    }, indent=2) + "\n", encoding="utf-8")
    print(f"COLAB_BUNDLE_OK {BUNDLE} ({BUNDLE.stat().st_size} bytes, {len(entries)} files)")
    print(f"COLAB_INPUT_MANIFEST {MANIFEST}")


if __name__ == "__main__":
    main()
