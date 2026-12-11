"""Write the Python name table, python-doc-links.json, from a Sphinx inventory.

Usage: python3 tools/build-python-map.py INVENTORY BASE_URL > MAP

INVENTORY is a Sphinx objects.inv file (version 2), such as the one the
Python documentation publishes at https://docs.python.org/3.14/objects.inv;
the repository keeps the one the table is built from under tools/inventories/,
so a rebuild gives the same table. BASE_URL is the documentation's address,
which the inventory's relative URIs are under.

The table keeps the Python domain's objects (modules, functions, classes,
methods, attributes, data, exceptions), each name's URI as the inventory
writes it (a trailing $ stands for the name), and the list of module names,
which the filter needs to tell a module (math) from a built-in (len).
"""

import json
import sys
import zlib
from pathlib import Path

HEADER = b"# Sphinx inventory version 2\n"
ROLES = {"module", "function", "class", "method", "classmethod",
         "staticmethod", "attribute", "property", "data", "exception",
         "type"}


def read_inventory(data: bytes) -> list:
    """The (name, domain:role, uri) entries of a version 2 inventory."""
    if not data.startswith(HEADER):
        raise SystemExit("not a Sphinx inventory version 2 file")
    lines = data.split(b"\n", 4)
    if len(lines) < 5 or b"zlib" not in lines[3]:
        raise SystemExit("inventory body is not zlib-compressed")
    entries = []
    for line in zlib.decompress(lines[4]).decode("utf-8").splitlines():
        # name domain:role priority uri dispname; the name may hold spaces.
        parts = line.rsplit(" ", 3)
        if len(parts) < 4:
            continue
        head, _priority, uri, _dispname = parts
        name, _, role = head.rpartition(" ")
        if name:
            entries.append((name, role, uri))
    return entries


def build(entries: list, base: str) -> dict:
    names, modules = {}, []
    for name, role, uri in entries:
        domain, _, kind = role.partition(":")
        if domain != "py" or kind not in ROLES:
            continue
        # A name listed under two roles keeps its first entry's URL.
        names.setdefault(name, uri)
        if kind == "module":
            modules.append(name)
    if not names:
        raise SystemExit("the inventory has no Python objects")
    return {"base": base, "modules": sorted(set(modules)),
            "names": dict(sorted(names.items()))}


def main() -> int:
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    inventory, base = Path(sys.argv[1]), sys.argv[2]
    if not base.endswith("/"):
        raise SystemExit("BASE_URL must end with /")
    table = build(read_inventory(inventory.read_bytes()), base)
    json.dump(table, sys.stdout, indent=0, ensure_ascii=True)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
