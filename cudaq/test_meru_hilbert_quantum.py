"""Pytest verification suite for Meru-Pingala + HK-1 Hilbert-2D quantum bridge."""
from __future__ import annotations

import math
from pathlib import Path

import pytest

from meru_hilbert_quantum import (
    DEFAULT_PROFILES,
    HardwareProfile,
    _hilbert_xy2d_numpy,
    analyze_2d_qubit_locality,
    benchmark_cudaq_scaling,
    benchmark_pytorch_hyperq_hilbert2d,
    benchmark_triton_hilbert_coalescing,
    build_2d_defect_heatmap,
    estimate_physical_qubit_capacity,
    hilbert_d2xy,
    hilbert_xy2d,
    meru_binomial_sectors,
    meru_gray_decode,
    meru_gray_encode,
    meru_rank_fixed_weight,
    meru_subspace_compression_report,
    meru_subspace_dim,
    meru_unrank_fixed_weight,
    probe_gpu_quantum_backends,
    render_meru_hilbert_heatmap_png,
    simulate_hilbert_noisy_lattice,
)

REPO_ROOT = Path(__file__).resolve().parent.parent


def test_hilbert8_bit_exact_against_rtl_golden_vectors() -> None:
    """Prove Python hilbert_xy2d/d2xy matches all 65,536 HK-1 RTL vectors."""
    golden_path = REPO_ROOT / "hk1" / "vectors" / "hilbert8.txt"
    assert golden_path.exists(), f"Missing golden RTL vector table: {golden_path}"

    checked = 0
    for line in golden_path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        # Format in hk1/vectors/hilbert8.txt is "<index> <x> <y>" (see hk1/jayah/verify_parity.c)
        d_rtl, x, y = int(parts[0]), int(parts[1]), int(parts[2])
        assert hilbert_xy2d(x, y, order=8) == d_rtl
        assert hilbert_d2xy(d_rtl, order=8) == (x, y)
        checked += 1

    assert checked == 65536


def test_hilbert_unit_manhattan_adjacency_order4() -> None:
    """Every consecutive pair (d, d+1) must be unit Manhattan adjacent on 16x16 grid."""
    prev_x, prev_y = hilbert_d2xy(0, order=4)
    for d in range(1, 256):
        x, y = hilbert_d2xy(d, order=4)
        assert abs(x - prev_x) + abs(y - prev_y) == 1
        assert hilbert_xy2d(x, y, order=4) == d
        prev_x, prev_y = x, y


def test_meru_gray_code_single_bit_transitions() -> None:
    """Adjacent Meru-Pingala Gray codes differ by Hamming distance == 1 and invert cleanly."""
    prev = meru_gray_encode(0)
    assert meru_gray_decode(prev) == 0
    for k in range(1, 1024):
        g = meru_gray_encode(k)
        assert (g ^ prev).bit_count() == 1
        assert meru_gray_decode(g) == k
        prev = g


def test_meru_binomial_and_combinadic_bijection() -> None:
    """Combinadic rank/unrank forms a strict bijection on fixed-Hamming-weight sectors."""
    n = 8
    sectors = meru_binomial_sectors(n)
    assert sum(sectors) == (1 << n)
    assert meru_subspace_dim(n, 2) == 1 + 8 + 28

    for w in range(n + 1):
        seen_bits = set()
        for r in range(math.comb(n, w)):
            bits = meru_unrank_fixed_weight(r, n, w)
            assert bits.bit_count() == w
            assert meru_rank_fixed_weight(bits, n) == r
            seen_bits.add(bits)
        assert len(seen_bits) == math.comb(n, w)


def test_2d_locality_hotspot_defragmentation() -> None:
    """Hilbert-2D preserves contiguous 2D hotspots with far fewer 1D memory segments than Row-Major."""
    m = analyze_2d_qubit_locality(order=4)  # 16x16 = 256 qubits
    assert m.n_qubits == 256
    assert m.n_couplers == 480
    assert m.hilbert_median_stride == 1.0
    assert m.hilbert_unit_stride_frac > 0.5
    assert m.hilbert_hotspot_segments == 1
    assert m.row_major_hotspot_segments == 4
    assert m.hilbert_hotspot_segments < m.row_major_hotspot_segments


def test_capacity_bounds_respect_exponential_physics_wall() -> None:
    """Verify VRAM limits strictly obey exact 2^n and 4^n scaling (no magical compression)."""
    caps = {p.name: estimate_physical_qubit_capacity(p) for p in DEFAULT_PROFILES}

    t4 = caps["Colab T4 (16 GB)"]
    assert t4["lane_exact_statevector_c64_qubits"] == 30
    assert t4["lane_exact_statevector_c128_qubits"] == 29
    assert t4["lane_exact_noisy_density_matrix_c64_qubits"] == 15

    l4 = caps["Colab L4 / RTX 4090 (24 GB)"]
    assert l4["lane_exact_statevector_c64_qubits"] == 31
    assert l4["lane_exact_noisy_density_matrix_c64_qubits"] == 15

    h100 = caps["A100 / H100 (80 GB)"]
    assert h100["lane_exact_statevector_c64_qubits"] == 33
    assert h100["lane_exact_statevector_c128_qubits"] == 32
    assert h100["lane_exact_noisy_density_matrix_c64_qubits"] == 16

    # Monotonic increase with VRAM
    node = caps["8x H100 NVLink Node (640 GB)"]
    assert node["lane_exact_statevector_c64_qubits"] == 36
    assert node["lane_clifford_stabilizer_qec_qubits"] > h100["lane_clifford_stabilizer_qec_qubits"]


def test_noisy_trajectory_simulation_conserves_norm_and_probability() -> None:
    """Monte Carlo Kraus amplitude damping preserves unit norm and probability sum == 1."""
    res_clean = simulate_hilbert_noisy_lattice(order=1, depth=2, trajectories=16, base_gamma=0.0, hotspot_gamma=0.0, seed=42)
    assert res_clean["mode"] == "NUMPY_VERIFIED_CPU"
    assert res_clean["n_qubits"] == 4
    assert res_clean["max_norm_error"] < 1e-5
    assert abs(sum(res_clean["meru_sector_probabilities"]) - 1.0) < 1e-4
    assert abs(res_clean["even_parity_prob"] + res_clean["odd_parity_prob"] - 1.0) < 1e-4

    res_noisy = simulate_hilbert_noisy_lattice(order=1, depth=3, trajectories=32, base_gamma=0.05, hotspot_gamma=0.25, seed=42)
    assert res_noisy["max_norm_error"] < 1e-5
    assert abs(sum(res_noisy["meru_sector_probabilities"]) - 1.0) < 1e-4
    # Strong amplitude damping must shift weight toward lower excitation sectors (|0...0>)
    assert res_noisy["meru_sector_probabilities"][0] > res_clean["meru_sector_probabilities"][0]


def test_probe_backends_never_fabricates_unavailable_runtimes() -> None:
    """Backend probe returns explicit mode strings for PyTorch, Triton, and CUDA-Q."""
    probe = probe_gpu_quantum_backends(n_qubits=4, batch_trajectories=8, n_streams=2, shots=100)
    assert set(probe.keys()) == {"pytorch_hyperq", "triton_fused_kernel", "cudaq"}
    for key, val in probe.items():
        assert "mode" in val, f"Missing mode tag for {key}"
        assert val["mode"].startswith(("LIVE_", "DRY_RUN_"))


def test_render_heatmap_png(tmp_path: Path) -> None:
    """Heatmap renderer writes a valid non-empty PNG."""
    out = tmp_path / "meru_heatmap.png"
    res = render_meru_hilbert_heatmap_png(out, grid_order=4)
    assert res == out
    assert out.exists() and out.stat().st_size > 10_000


def test_invalid_inputs_fail_closed() -> None:
    """Boundary and invalid arguments must raise ValueError cleanly."""
    with pytest.raises(ValueError):
        hilbert_xy2d(-1, 0, order=4)
    with pytest.raises(ValueError):
        hilbert_xy2d(16, 0, order=4)
    with pytest.raises(ValueError):
        hilbert_d2xy(256, order=4)
    with pytest.raises(ValueError):
        meru_gray_encode(-1)
    with pytest.raises(ValueError):
        meru_unrank_fixed_weight(999, 4, 2)
    with pytest.raises(ValueError):
        estimate_physical_qubit_capacity(HardwareProfile("Bad", -1.0))
    with pytest.raises(ValueError):
        build_2d_defect_heatmap(3)  # not a power of 2
    with pytest.raises(ValueError):
        simulate_hilbert_noisy_lattice(order=3, depth=1, trajectories=1)


def test_vectorized_hilbert_xy2d_matches_scalar() -> None:
    """Vectorized NumPy Hilbert-2D permutation matches bit-exact scalar implementation."""
    import numpy as np

    order = 4
    side = 1 << order
    yy, xx = np.mgrid[0:side, 0:side]
    vec = _hilbert_xy2d_numpy(xx.ravel(), yy.ravel(), order=order)
    expected = np.array([hilbert_xy2d(int(x), int(y), order=order) for x, y in zip(xx.ravel(), yy.ravel())])
    assert np.array_equal(vec, expected)


def test_meru_subspace_compression_and_parity_verified() -> None:
    """Verify Meru-Pingala C(n,k) subspace compression ratios and bijection parity."""
    rpt = meru_subspace_compression_report(n_qubits_list=(8, 16, 32), max_k_list=(1, 2, 3), verify_n=10)
    assert rpt["parity_verified"] is True
    assert rpt["parity_and_bijection_errors"] == 0
    # sum_{w=0}^3 C(10, w) = 1 + 10 + 45 + 120 = 176
    assert rpt["checked_states"] == 176
    row16 = [r for r in rpt["scaling"] if r["n_qubits"] == 16][0]
    assert row16["full_hilbert_dim"] == 65536
    assert row16["sectors"]["k_le_2"]["subspace_dim"] == 1 + 16 + 120
    assert row16["sectors"]["k_le_2"]["compression_ratio_vs_2n"] > 400.0


def test_v3_gpu_benchmarks_fail_closed_or_live() -> None:
    """v3 CUDA-Q, PyTorch HyperQ, and Triton coalescing functions emit valid LIVE_ or DRY_RUN_ modes."""
    cq = benchmark_cudaq_scaling(qubit_counts=(4, 8), shots=100)
    assert cq["mode"].startswith(("LIVE_", "DRY_RUN_"))
    if cq["mode"] == "LIVE_CUDAQ":
        assert len(cq["ghz_scaling"]) == 2
        assert cq["hilbert2d_16q_lattice"]["n_qubits"] == 16

    hq = benchmark_pytorch_hyperq_hilbert2d(qubit_configs=(8,), batch_trajectories=16, n_streams=2, depth=1)
    assert hq["mode"].startswith(("LIVE_", "DRY_RUN_"))
    if hq["mode"] == "LIVE_PYTORCH_CUDA_HYPERQ":
        b0 = hq["benchmarks"][0]
        assert b0["max_norm_error"] < 1e-4

    tr = benchmark_triton_hilbert_coalescing(grid_order=6, tile_order=2, n_iters=2)
    assert tr["mode"].startswith(("LIVE_", "DRY_RUN_"))
    if tr["mode"] == "LIVE_TRITON_GPU":
        assert tr["hilbert_vs_row_major_coalescing"]["bit_exact_parity"] is True
