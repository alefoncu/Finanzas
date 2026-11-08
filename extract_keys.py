#!/usr/bin/env python3
"""Lists every user-facing string key (loc("...")) and reports the ones missing in es.lproj."""
import re, glob, sys, os
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Finanzas")
keys = set()
for f in glob.glob(root + "/**/*.swift", recursive=True):
    for m in re.finditer(r'loc\("((?:[^"\\]|\\.)*)"', open(f).read()):
        keys.add(m.group(1))
es = open(root + "/Resources/es.lproj/Localizable.strings").read() if os.path.exists(root + "/Resources/es.lproj/Localizable.strings") else ""
have = set(re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', es, re.M))
missing = sorted(keys - have)
if "--missing" in sys.argv:
    print("\n".join(missing))
else:
    print(f"{len(keys)} keys, {len(missing)} missing in es")
