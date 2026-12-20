#!/usr/bin/env python3
"""Fail-closed secret & private-infra leak scanner for hello-os repository and public posts."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

PATTERNS = [
    ("OpenAI/Stripe-like sk-", re.compile(r"\bsk-[A-Za-z0-9_-]{20,}\b")),
    ("Poncho key", re.compile(r"\bpk_poncho_[A-Za-z0-9]{16,}\b")),
    ("GitHub PAT", re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b")),
    ("NPM token", re.compile(r"\bnpm_[A-Za-z0-9]{20,}\b")),
    ("HF token", re.compile(r"\bhf_[A-Za-z0-9]{20,}\b")),
    ("Private key block", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----")),
    ("Raw 64-hex private key assignment", re.compile(r"(?i)(?:private_key|privkey|secret_key|mnemonic)\s*[:=]\s*['\"]?(?:0x)?[0-9a-fA-F]{64}")),
    ("Alchemy API key URL", re.compile(r"alchemy\.com/v2/[A-Za-z0-9_-]{20,}")),
    ("Internal node0 IP", re.compile(r"\b139\.144\.213\.131\b")),
    ("Internal cluster IP", re.compile(r"\b10\.66\.0\.\d+\b")),
]

SKIP_DIRS = {".git", ".venv", "__pycache__", "node_modules"}
SKIP_EXTS = {".gds", ".png", ".pdf", ".elf", ".bin", ".vvp", ".o", ".a", ".tar", ".gz", ".zip"}


def main():
    hits = []
    scanned = 0
    for p in sorted(ROOT.rglob("*")):
        if any(part in SKIP_DIRS for part in p.parts):
            continue
        if not p.is_file() or p.suffix.lower() in SKIP_EXTS:
            continue
        if p.name == "leak_audit.py":
            continue
        try:
            text = p.read_text(encoding="utf-8", errors="ignore")
        except Exception:
            continue
        scanned += 1
        rel = p.relative_to(ROOT)
        for label, rx in PATTERNS:
            for m in rx.finditer(text):
                line_no = text.count("\n", 0, m.start()) + 1
                hits.append(f"{rel}:{line_no} [{label}]")

    if hits:
        print(f"[FAIL] {len(hits)} potential leaks found across {scanned} files:")
        for h in hits[:30]:
            print("  -", h)
        sys.exit(1)
    print(f"[PASS] 0 secret/infra leaks across {scanned} text files in {ROOT}")


if __name__ == "__main__":
    main()
