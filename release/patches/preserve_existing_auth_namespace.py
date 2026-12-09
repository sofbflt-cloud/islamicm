#!/usr/bin/env python3
"""Preserve the existing Durable Object name so current accounts remain addressable."""
from pathlib import Path
import sys

target = Path(sys.argv[1] if len(sys.argv) > 1 else "worker/src.js")
source = target.read_text(encoding="utf-8")
new = "const AUTH_OBJECT_NAME = 'qaf-auth-directory-v1';"
old = "const AUTH_OBJECT_NAME = 'muslim-auth-directory-v1';"
if new in source and old not in source:
    print(f"Already aligned: {target}")
    raise SystemExit(0)
if source.count(old) != 1:
    raise SystemExit(f"Expected one auth namespace constant in {target}; found {source.count(old)}")
target.write_text(source.replace(old, new, 1), encoding="utf-8")
print(f"Preserved existing QafAuth directory namespace in {target}")
