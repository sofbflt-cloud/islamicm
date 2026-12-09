#!/usr/bin/env python3
"""Apply the syntax correction required by the archived Flutter source."""
from pathlib import Path
import sys

target = Path(sys.argv[1] if len(sys.argv) > 1 else "mobile/lib/main.dart")
source = target.read_text(encoding="utf-8")
broken = "          ]))))),\n        ),\n      );"
fixed = "          ]))))),\n      );"
if fixed in source and broken not in source:
    print(f"Already corrected: {target}")
    raise SystemExit(0)
if source.count(broken) != 1:
    raise SystemExit(f"Expected one known broken VerifyPage closure in {target}; found {source.count(broken)}")
target.write_text(source.replace(broken, fixed, 1), encoding="utf-8")
print(f"Corrected VerifyPage widget syntax in {target}")
