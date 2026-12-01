#!/usr/bin/env python3
"""Syntax-only check of all Swift sources with tree-sitter (no type checking!)."""
import sys, pathlib
from tree_sitter_language_pack import get_parser
p = get_parser("swift")
bad = 0
for f in sorted(pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").rglob("*.swift")):
    tree = p.parse(f.read_bytes())
    errs = []
    def walk(n):
        if n.type == "ERROR" or n.is_missing:
            errs.append(n)
        for c in n.children:
            walk(c)
    walk(tree.root_node)
    status = "OK" if not errs else f"{len(errs)} syntax issue(s)"
    print(f"{status:22s} {f}")
    for e in errs[:5]:
        print(f"    line {e.start_point[0]+1}: {e.type} {f.read_bytes()[e.start_byte:e.end_byte][:80]!r}")
    bad += bool(errs)
sys.exit(1 if bad else 0)
