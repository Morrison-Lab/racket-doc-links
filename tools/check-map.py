"""Check that every URL in racket-doc-links.json names an anchor that exists.

Usage: python3 tools/check-map.py DOC_DIR [MAP]

DOC_DIR is an installed Racket documentation tree (for example
/usr/share/doc/racket), laid out as docs.racket-lang.org is. Each URL's page
must exist there and hold an element whose name or id is the URL's decoded
fragment. Exits 1 and lists the failures when any URL does not resolve.
"""

import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

PREFIX = "https://docs.racket-lang.org/"
ANCHOR = re.compile(r'\b(?:name|id)="([^"]+)"')


def anchors(page: Path, cache: dict) -> set:
    if page not in cache:
        text = page.read_text(encoding="utf-8", errors="replace")
        cache[page] = {unquote(a.replace("&quot;", '"').replace("&amp;", "&"))
                       for a in ANCHOR.findall(text)}
    return cache[page]


def main() -> int:
    doc_dir = Path(sys.argv[1])
    map_path = Path(sys.argv[2] if len(sys.argv) > 2 else
                    "_extensions/racket-doc-links/racket-doc-links.json")
    table = json.loads(map_path.read_text(encoding="utf-8"))
    cache: dict = {}
    failures = []
    for name, url in sorted(table.items()):
        if not url.startswith(PREFIX):
            failures.append(f"{name}: not a docs.racket-lang.org URL: {url}")
            continue
        parts = urlsplit(url)
        page = doc_dir / unquote(parts.path.removeprefix("/"))
        if not page.is_file():
            failures.append(f"{name}: no page {page}")
            continue
        if parts.fragment and unquote(parts.fragment) not in anchors(page, cache):
            failures.append(f"{name}: no anchor {unquote(parts.fragment)} in {page}")
    for line in failures:
        print(line)
    print(f"checked {len(table)} links, {len(failures)} failed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
