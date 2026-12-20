#!/usr/bin/env python3
"""hello-os CUDA-Q kernel: Bell-state sampler as Meru parity probe.

CUDA-Q is NVIDIA's quantum-classical programming model. This small
kernel is the quantum sibling of the hello-os CUDA kernel: it prepares
a two-qubit Bell state and samples it. Even/odd parity counts are
reported so the run can be compared with the deterministic Meru
Gray-code parity used by the Shiva router.

Run (Colab GPU runtime):
    pip install cudaq
    python3 hello_os/cudaq/hello_cudaq_kernel.py [--target nvidia]

Without CUDA-Q installed it prints an explicit DRY_RUN_NO_CUDAQ state;
it never fabricates sample counts.
"""
from __future__ import annotations

import argparse
import json


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", default=None, help="CUDA-Q target, e.g. nvidia")
    parser.add_argument("--shots", type=int, default=1000)
    args = parser.parse_args()

    try:
        import cudaq
    except ImportError:
        print(json.dumps({"mode": "DRY_RUN_NO_CUDAQ", "install": "pip install cudaq"}))
        return 0

    if args.target:
        cudaq.set_target(args.target)

    @cudaq.kernel
    def bell_kernel():
        qubits = cudaq.qvector(2)
        h(qubits[0])
        cx(qubits[0], qubits[1])
        mz(qubits)

    result = cudaq.sample(bell_kernel, shots_count=args.shots)
    counts = dict(result.items()) if hasattr(result, "items") else {}
    even = sum(v for k, v in counts.items() if str(k).count("1") % 2 == 0)
    odd = sum(v for k, v in counts.items() if str(k).count("1") % 2 == 1)
    print(json.dumps({
        "mode": "LIVE_CUDAQ",
        "target": args.target or "default",
        "counts": {str(k): int(v) for k, v in counts.items()},
        "even_parity": int(even),
        "odd_parity": int(odd),
        "shots": args.shots,
    }, indent=1))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
