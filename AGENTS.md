<!-- ai-config:begin (managed by Morrison-Lab/ai-config scripts/wire-repo-config.py) -->
## Cross-project agent rules (ai-config)

This repository follows the maintainer's cross-project agent rules in
[Morrison-Lab/ai-config](https://github.com/Morrison-Lab/ai-config).
If your harness has not already loaded them (Claude Code loads them through
the ai-config plugin), read
[AGENTS.md](https://github.com/Morrison-Lab/ai-config/blob/main/AGENTS.md)
before starting work, and follow it alongside this file.
This file's own instructions add to those rules, and win only where they are
more specific.

Also follow [*Principles of Scientific Computing*](https://morrison-lab.github.io/psc/)
(source: <https://github.com/Morrison-Lab/psc>) for code and, for prose,
[*Principles of Scientific Writing*](https://morrison-lab.github.io/psw/)
(source: <https://github.com/Morrison-Lab/psw>).
<!-- ai-config:end -->

## This repository

A Quarto extension, `racket-doc-links`, that links Racket and Python names in a page to their definitions on docs.racket-lang.org and docs.python.org.
The README says what it links and what it leaves alone.

- `_extensions/racket-doc-links/racket-doc-links.lua` --- the filter's shared core: settings, inline code becomes pandoc links, tabs, and each page's code-block links go to the browser as a JSON `<script>` tag.
- `_extensions/racket-doc-links/racket.lua`, `python.lua` --- one module per language: what its code uses, binds and imports, and each name's URL.
- `_extensions/racket-doc-links/racket-doc-links.js`, `.css` --- apply those links inside highlighted code blocks, keeping the highlighter's spans;
  `racket-doc-links-racket.js` and `racket-doc-links-python.js` find each language's names in a block.
- `_extensions/racket-doc-links/racket-doc-links.json` --- generated; never edit it by hand.
  Rebuild it with `racket tools/build-map.rkt racket rackunit > _extensions/racket-doc-links/racket-doc-links.json`
  and check it with `python3 tools/check-map.py /usr/share/doc/racket`.
  Both need the `racket-doc` package; in a cloud session, where dpkg skips `/usr/share/doc`, unpack it with `apt-get download racket-doc && dpkg-deb -x`.
  `check-generated-files.yml` fails a pull request whose table is stale.
- `_extensions/racket-doc-links/python-doc-links.json` --- generated; never edit it by hand.
  Rebuild it with `python3 tools/build-python-map.py tools/inventories/python-3.14.inv https://docs.python.org/3.14/ > _extensions/racket-doc-links/python-doc-links.json`.
  The inventory is docs.python.org's `objects.inv`, kept in the repository so the rebuild is the same everywhere.
  `python3 -m pytest tools/tests` tests the builder.
- Test a change by rendering the project (`quarto render`) and reading the links in its HTML.
  `example.qmd` mixes Racket and Python, and `racket-only.qmd` holds Racket code only, which is where unclassed inline code is read as Racket alone.
  `div-titles.qmd` holds one div of each titled kind, and `tools/tests/test_div_titles.py` renders it and checks that only the bodies link.
  `tabset.qmd`, `pseudocode.qmd` and `no-code.qmd` hold language tabs, a page of pseudocode and a page with no code block, and `tools/tests/test_inline_language.py` renders them and checks which inline code links.
- Sites add the extension with `quarto add Morrison-Lab/racket-doc-links`.
  Bump `version` in `_extension.yml` with each change a site should pick up, and tag the release.
