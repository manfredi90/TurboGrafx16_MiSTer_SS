#!/usr/bin/env python3
"""Two OSD options must not share a status bit: an upstream option can take the bits of a
savestate option in a merge that has no conflict. Usage: check-conf.py <core>.sv"""
import re
import sys

DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUV"
ENTRY = re.compile(r'^(?:[HhDd][0-9A-Z])*(?:P\d+)?(?:[HhDd][0-9A-Z])*([OoRrTt])(\[[\d:]+\]|[0-9A-V]{1,2}),([^,]*)')

text = open(sys.argv[1], encoding="utf-8").read()
text = text[re.search(r"CONF_STR\s*=\s*\{", text).end():]
text = re.sub(r"^\s*//.*$", "", text[:text.index("BUILD_DATE")], flags=re.M)

used, bad = {}, 0
for string in re.findall(r'"([^"]*)"', text):
    for entry in string.split(";"):
        m = ENTRY.match(entry)
        if not m:
            continue
        kind, bits, name = m.groups()
        if bits[0] == "[":
            n = [int(x) for x in bits[1:-1].split(":")]
        else:
            n = [DIGITS.index(c) + (32 if kind.islower() else 0) for c in bits]
        for bit in range(min(n), max(n) + 1):
            if used.setdefault(bit, name) != name:
                print(f"::error::status bit {bit} is used by '{used[bit]}' and by '{name}'")
                bad = 1
print(f"{sys.argv[1]}: {len(used)} status bits")
sys.exit(bad or not used)
