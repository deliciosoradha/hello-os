"""Unit tests for hello-os repository helper scripts (leak audit, GDS preview, Colab map metrics)."""
from __future__ import annotations

import ctypes
import json
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPTS_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPTS_DIR.parent
sys.path.insert(0, str(SCRIPTS_DIR))

import leak_audit  # noqa: E402
import render_colab_maps  # noqa: E402
import render_gds_preview  # noqa: E402


def _gds_record(rec_type: int, payload: bytes = b"") -> bytes:
    return struct.pack(">HH", 4 + len(payload), rec_type) + payload


def _make_minimal_gds(path: Path) -> Path:
    """Create a syntactically valid minimal GDSII binary with one cell and two rectangles."""
    xy_die = struct.pack(">10i", 0, 0, 10000, 0, 10000, 10000, 0, 10000, 0, 0)
    xy_cell = struct.pack(">10i", 1000, 1000, 4000, 1000, 4000, 3000, 1000, 3000, 1000, 1000)
    buf = b"".join(
        [
            _gds_record(render_gds_preview.BGNSTR, b"\x00" * 24),
            _gds_record(render_gds_preview.STRNAME, b"TEST_TOP\x00\x00"),
            # Full-die prBoundary (layer 100)
            _gds_record(render_gds_preview.BOUNDARY),
            _gds_record(render_gds_preview.LAYER, struct.pack(">h", 100)),
            _gds_record(render_gds_preview.XY, xy_die),
            _gds_record(render_gds_preview.ENDEL),
            # Inner active metal shape (layer 10)
            _gds_record(render_gds_preview.BOUNDARY),
            _gds_record(render_gds_preview.LAYER, struct.pack(">h", 10)),
            _gds_record(render_gds_preview.XY, xy_cell),
            _gds_record(render_gds_preview.ENDEL),
            _gds_record(render_gds_preview.ENDSTR),
        ]
    )
    path.write_bytes(buf)
    return path


def test_gds_real8_conversion_and_transform() -> None:
    assert render_gds_preview.ieee_from_gds_real8(b"\x00" * 8) == 0.0
    # 1.0 in GDSII excess-64 base-16 format: exp=65 (0x41), mantissa=1/16 (0x10...)
    one_bytes = bytes([0x41, 0x10, 0, 0, 0, 0, 0, 0])
    assert abs(render_gds_preview.ieee_from_gds_real8(one_bytes) - 1.0) < 1e-12
    tx, ty = render_gds_preview.transform_pt(2.0, 3.0, 10.0, 20.0, mirror_x=True, angle_deg=90.0)
    assert abs(tx - 13.0) < 1e-9
    assert abs(ty - 22.0) < 1e-9


def test_render_gds_preview_minimal_gds(tmp_path: Path) -> None:
    gds_file = _make_minimal_gds(tmp_path / "mini.gds")
    out_png = tmp_path / "mini.png"
    render_gds_preview.render(gds_file, out_png, "Test Title", "Test Subtitle")
    assert out_png.exists() and out_png.stat().st_size > 2000


def test_extract_summary_metrics_real_gt2n_hello_soc() -> None:
    gt2n_dir = REPO_ROOT / "artifacts" / "gt2n" / "hello_soc"
    if not (gt2n_dir / "6_report.json").exists():
        pytest.skip("GT2N hello_soc 6_report.json not yet generated")
    m = render_colab_maps.extract_summary_metrics(gt2n_dir)
    assert m["fmax_ghz"] > 3.0
    assert m["die_area_um2"] < 200.0
    assert m["drc_errors"] == 0
    assert m["wirelength_um"] > 0


def test_sha256_file_determinism(tmp_path: Path) -> None:
    f = tmp_path / "sample.bin"
    f.write_bytes(b"hello-os-v2")
    h1 = render_colab_maps.sha256_file(f)
    h2 = render_colab_maps.sha256_file(f)
    assert h1 == h2 and len(h1) == 64


def test_leak_audit_patterns_catch_secrets_and_private_ips() -> None:
    samples = [
        "token = ghp_" + "A" * 36,
        "key = sk-" + "B" * 32,
        "host = 139." + "144.213.131",
        "lan = 10." + "66.0.42",
        "-----BEGIN OPENSSH " + "PRIVATE KEY-----",
    ]
    for sample in samples:
        matched = any(rx.search(sample) for _, rx in leak_audit.PATTERNS)
        assert matched, f"Expected leak pattern to trigger on synthetic sample: {sample}"

    clean = json.dumps({"repo": "https://github.com/deliciosoradha/hello-os", "node": "2nm GT2N"})
    assert not any(rx.search(clean) for _, rx in leak_audit.PATTERNS)


URGENCY_RX = re.compile(
    r"\b(" + "|".join(["h" + "oy", "t" + "oday", "ur" + "gente", "ur" + "gent", "dead" + "line"])
    + r")\b|" + "|".join(["aho" + "ra mismo", "cier" + "re es duro"]),
    re.I,
)
INTERNAL_MILESTONE_RX = re.compile(r"(?<!Cortex-)\bM[1-5]\b|\bGate\s*[12]\b|orchestrator_|teamwork_", re.I)


def test_hk1_timing_closure_comparison_accepted() -> None:
    """Both ASAP7 and GT2N hk1_top post-closure reports must be accepted with DRC=0, LEC=PASS, and improved setup WNS."""
    cmp_path = REPO_ROOT / "artifacts" / "local" / "hk1_timing_closure_comparison.json"
    assert cmp_path.exists(), f"Missing timing closure report: {cmp_path}"
    data = json.loads(cmp_path.read_text(encoding="utf-8"))
    pdk_results = data["pdk_results"]

    for key in ("asap7_hk1_top", "gt2n_hk1_top"):
        entry = pdk_results[key]
        assert entry["accepted"] is True
        assert entry["delta"]["accepted"] is True
        after = entry["after"]
        before = entry["before"]
        assert after["drc_errors"] == 0
        assert after["lec_status"] == "PASS"
        assert after["setup_wns_ps"] > before["setup_wns_ps"]
        assert after["setup_tns_ps"] > before["setup_tns_ps"]

    assert pdk_results["asap7_hk1_top"]["after"]["setup_wns_ps"] > 0.0
    assert pdk_results["asap7_hk1_top"]["after"]["setup_tns_ps"] == 0.0


def test_papers_tex_and_pdfs_clean() -> None:
    """Compiled paper PDFs and .tex sources must contain zero PENDING_ macros, zero urgency terms, and zero leaks."""
    papers_dir = REPO_ROOT / "docs" / "papers"
    stems = [
        "hello_os_v2_asap7_gt2n_silicon_paper",
        "radhika_deterministic_fastlane_paper",
    ]
    pdftotext_bin = shutil.which("pdftotext")

    for stem in stems:
        tex_path = papers_dir / f"{stem}.tex"
        pdf_path = papers_dir / f"{stem}.pdf"
        assert tex_path.exists(), f"Missing TeX source: {tex_path}"
        assert pdf_path.exists() and pdf_path.stat().st_size > 10_000, f"Missing/empty PDF: {pdf_path}"

        tex_txt = tex_path.read_text(encoding="utf-8")
        assert "PENDING_" not in tex_txt
        assert URGENCY_RX.search(tex_txt) is None
        for label, rx in leak_audit.PATTERNS:
            assert rx.search(tex_txt) is None, f"Leak {label} in {tex_path}"

        if pdftotext_bin:
            pdf_txt = subprocess.check_output([pdftotext_bin, str(pdf_path), "-"], text=True)
            assert len(pdf_txt) > 1000
            assert "PENDING_" not in pdf_txt
            assert URGENCY_RX.search(pdf_txt) is None
            for label, rx in leak_audit.PATTERNS:
                assert rx.search(pdf_txt) is None, f"Leak {label} in {pdf_path}"


def test_post_milestone_public_doc_clean() -> None:
    """Public milestone post must exist with repo/Zenodo links and zero leaks, urgency, or internal milestone markers."""
    pub_path = REPO_ROOT / "docs" / "POST_MILESTONE_PUBLIC.md"
    assert pub_path.exists(), f"Missing public summary: {pub_path}"
    txt = pub_path.read_text(encoding="utf-8")
    assert "https://github.com/deliciosoradha/hello-os" in txt
    assert "https://zenodo.org" in txt
    assert URGENCY_RX.search(txt) is None
    assert INTERNAL_MILESTONE_RX.search(txt) is None
    for label, rx in leak_audit.PATTERNS:
        assert rx.search(txt) is None, f"Leak {label} in {pub_path}"


def test_hk1_core_c_depth_clamp_parity(tmp_path: Path) -> None:
    """Compile hk1_core.c cleanly and verify PHI_Q15 depth>11 clamp & mod108 parity."""
    gcc_bin = shutil.which("gcc")
    if not gcc_bin:
        pytest.skip("gcc not installed")

    jayah_dir = REPO_ROOT / "hk1" / "jayah"
    src_path = jayah_dir / "hk1_core.c"
    so_path = tmp_path / "libhk1_core.so"
    subprocess.run(
        [
            gcc_bin,
            "-O1",
            "-Wall",
            "-Wextra",
            "-Werror",
            "-shared",
            "-fPIC",
            f"-I{jayah_dir}",
            str(src_path),
            "-o",
            str(so_path),
        ],
        check=True,
    )

    lib = ctypes.CDLL(str(so_path))
    lib.hk1_rfc_mac.argtypes = [ctypes.c_uint8, ctypes.c_uint8, ctypes.c_uint8]
    lib.hk1_rfc_mac.restype = ctypes.c_uint16
    lib.hk1_mod108.argtypes = [ctypes.c_uint32]
    lib.hk1_mod108.restype = ctypes.c_uint8

    recip_q15 = (
        32768, 16384, 10923, 8192, 6554, 5461, 4681, 4096,
        3641, 3277, 2979, 2731, 2521, 2341, 2185, 2048,
    )
    phi_q15 = (32768, 20252, 12516, 7735, 4781, 2955, 1826, 1129, 698, 431, 266, 164)

    for ch in (0, 1, 65, 255):
        for pos in range(16):
            val_d11 = lib.hk1_rfc_mac(ch, pos, 11)
            for depth in range(16):
                stage1 = ((ch * 432) * recip_q15[pos & 0x0F] + 16384) >> 15
                d = depth & 0x0F
                stage2 = (stage1 * phi_q15[11 if d > 11 else d] + 16384) >> 15
                expected = min(stage2, 65535)
                got = lib.hk1_rfc_mac(ch, pos, depth)
                assert got == expected, f"Mismatch ch={ch} pos={pos} depth={depth}: {got} != {expected}"
                if depth in (11, 12, 13, 14, 15):
                    assert got == val_d11

    assert lib.hk1_mod108(0) == 1
    assert lib.hk1_mod108(108) == 1
    assert lib.hk1_mod108(107) == 0
    assert lib.hk1_mod108(0xFFFFFFFF) == 0
