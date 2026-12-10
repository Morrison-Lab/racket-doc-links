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

A Quarto extension, `racket-doc-links`, that links Racket names in a page to their definitions on docs.racket-lang.org.
The README says what it links and what it leaves alone.

- `_extensions/racket-doc-links/racket-doc-links.lua` --- the filter: inline code becomes pandoc links, and each page's code-block links go to the browser as a JSON `<script>` tag.
- `_extensions/racket-doc-links/racket-doc-links.js`, `.css` --- apply those links inside highlighted code blocks, keeping the highlighter's spans.
- `_extensions/racket-doc-links/racket-doc-links.json` --- generated; never edit it by hand.
  Rebuild it with `racket tools/build-map.rkt racket rackunit > _extensions/racket-doc-links/racket-doc-links.json`
  and check it with `python3 tools/check-map.py /usr/share/doc/racket`.
  Both need the `racket-doc` package; in a cloud session, where dpkg skips `/usr/share/doc`, unpack it with `apt-get download racket-doc && dpkg-deb -x`.
  `check-generated-files.yml` fails a pull request whose table is stale.
- Test a change by rendering `example.qmd` (`quarto render example.qmd`) and reading the links in its HTML.
- Sites add the extension with `quarto add Morrison-Lab/racket-doc-links`.
  Bump `version` in `_extension.yml` with each change a site should pick up, and tag the release.
