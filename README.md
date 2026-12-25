# racket-doc-links

A [Quarto](https://quarto.org/) extension that links each Racket and Python name in a page to its definition in the [Racket documentation](https://docs.racket-lang.org/) or the [Python documentation](https://docs.python.org/3/),
the way Quarto's [`code-link`](https://quarto.org/docs/output-formats/html-code.html#code-linking) option links R functions to their help pages.

- Inline code that names a Racket binding, such as `map`, or starts a form with one, such as `(map f L)`, becomes a link to that binding's entry in the Racket Reference.
  This works in every output format, PDF included.
- Inline code that names a Python built-in or standard-library name, such as `len`, `len(xs)` or `math.sqrt`, links to its entry in the Python documentation.
- In HTML, each name in a `racket` or `python` code block links to its entry too, without changing the code's highlighting.

Inline code with the class `racket` or `python`, or in a tab titled "Racket" or "Python", is read as that language.
Other inline code with no class is read only as the languages of the page's code blocks, in the order they first appear,
so on a page of Racket code `max` links to Racket's `max`, and `sum`, which Racket does not define, links nowhere rather than to Python's `sum`.
On a page with no code block at all, it is read as each language in turn, Racket first.
On a page whose code blocks are all something else, such as pseudocode in `text` blocks,
only a form in parentheses, such as `(cons x lst)`, links, to Racket's documentation,
so a pseudocode procedure named `sum` is not mistaken for Python's.

## Installation

```bash
quarto add Morrison-Lab/racket-doc-links
```

This installs the extension in `_extensions/Morrison-Lab/racket-doc-links/`.

## Usage

Add the filter to the document or project metadata:

```yaml
filters:
  - Morrison-Lab/racket-doc-links
```

The optional settings turn either half off:

```yaml
racket-doc-links:
  inline: true   # link inline code (default true)
  blocks: true   # link names in racket code blocks, in HTML (default true)
```

Write each setting as an unquoted `true` or `false`.
Anything else stops the render with an error.
`racket-doc-links: false` turns the extension off for one page.

## What is not linked

Inline code in the title of a theorem-type div (a definition, example or exercise, say), a proof, a remark, a solution or a callout is not linked, in either language.
Callouts include the types a page defines for [custom-callout](https://github.com/coatless-quarto/custom-callout).
The same name in the div's body is.

### Racket

- A name that the page binds itself with one of these forms:
  `define`, `define-syntax`, `define-syntax-rule`, `define/contract`, `define-values`,
  `lambda` (or `λ`), `case-lambda`,
  `let`, `let*`, `letrec`, `letrec*` (named `let` too), `let-values`, `let*-values`, `letrec-values`, `letrec-syntaxes+values`, `let/ec`, `let/cc`,
  `for`, `for*` and the `for/` and `for*/` forms (not the `/derived` ones),
  `struct` and `define-struct` (with the predicate, `struct:` name, accessors, mutators of mutable fields and the names that `#:constructor-name`, `#:extra-constructor-name`, `#:extra-name` and `#:name` give).
  A page that defines `rest` or `total` means its own definition, not the built-in one.
  The filter reads the code but does not expand macros,
  so a name bound by another form, such as a `match` pattern, still links.
  Quoted and quasiquoted data bind nothing, even inside an unquote (`,`).
  Here-strings (`#<<`) and escaped identifiers (`|a b|`) are not read.
- Inline code in a tab titled "R" of a `panel-tabset`, where `filter` is the R function.
- Inline code with a class other than `racket`, such as `` `map`{.r} ``.
- Names in comments (`;`, `#| |#` and `#;`), strings, character literals and numbers of a code block.
- Code blocks with a class other than `racket`, such as `scheme`.
- `...` and `_`, which in prose and pseudo-code mean "and so on" and "anything" far more often than the syntax-pattern forms.

### Python

- A name the page's python code binds:
  `def` and `class` names and `def`'s parameters, assignment targets (`x = ...`, `x, y = ...`, `x += ...`, `x: int = ...`),
  `for` targets (comprehensions too), `as` in `with` and `except`, `lambda` parameters, `:=`, and `global` and `nonlocal` names.
  Quarto runs a page's python chunks in one session, so a page that assigns `list = [1, 2]` means its own `list` everywhere on the page.
  A name a `match` pattern binds still links.
- A module name the page does not import: `math.sqrt` in a code block links only after `import math`.
  Imports resolve, so after `import numpy as np` or `from functools import reduce`, `np.mean` and `reduce` mean `numpy.mean` and `functools.reduce`.
  Inline code needs no import: `math.sqrt` in prose links.
- Names outside the standard library, such as `np.mean`: the table holds the Python documentation's own names only.
- An attribute of anything but a module or a built-in, such as `xs.append`, since the filter does not know what `xs` holds.
- A keyword argument's name, such as `key` in `sorted(xs, key=abs)`.
- Names in comments and strings, f-strings included.

## How it works

`racket-doc-links.json` maps each of the 2,718 names that `racket` and `rackunit` export to the URL of its definition on docs.racket-lang.org.
It is generated, not typed:
`tools/build-map.rkt` asks Racket's own documentation index (`setup/xref`) where each binding is documented,
and `tools/check-map.py` confirms that every URL's page and anchor exist in an installed documentation tree.

```bash
racket tools/build-map.rkt racket rackunit > _extensions/racket-doc-links/racket-doc-links.json
python3 tools/check-map.py /usr/share/doc/racket
```

Both need the Racket documentation installed (Debian and Ubuntu: the `racket-doc` package).
CI rebuilds the table with the Racket of GitHub's `ubuntu-latest` runner (8.18 as of 2026-12-10) and fails when the committed table differs,
so a new Racket release in Ubuntu shows up as a stale table to rebuild.

`python-doc-links.json` maps each name in the Python domain of the Python documentation's Sphinx inventory to its URL on docs.python.org,
with the list of module names.
`tools/build-python-map.py` writes it from the inventory the repository keeps in `tools/inventories/`,
so CI rebuilds the same table.
Replacing that file is how the table moves to a new Python release.

```bash
python3 tools/build-python-map.py tools/inventories/python-3.14.inv https://docs.python.org/3.14/ \
  > _extensions/racket-doc-links/python-doc-links.json
```

What each language counts as a use, a binding or an import is in its module, `racket.lua` or `python.lua`,
and `racket-doc-links.lua` does the rest for both: the settings, inline links, tabs, and the code-block links.
A language added later is one more module and one more browser script beside them.

Highlighted code cannot hold pandoc links, so for code blocks the filter writes only the links that page needs into a JSON `<script>` tag,
and `racket-doc-links.js` wraps the names that `racket-doc-links-racket.js` and `racket-doc-links-python.js` find in links when the page loads.
It leaves the highlighter's spans in place, so it works alongside [rainbow-parens](https://github.com/Morrison-Lab/rainbow-parens).

## Continuous integration

- `check-repo-hygiene.yml` runs gha's repository-hygiene suite on every push to `main` and every pull request: junk files, committed secrets, non-standard characters, new line breaks, typos, and YAML, workflow and Markdown lint.
  See the [gha documentation](https://github.com/Morrison-Lab/gha#readme) for the inputs that turn each check off or tune it.
- `claude.yml` answers `@claude` mentions from trusted users, and `claude-code-review.yml` reviews each pull request.
  Both need the `CLAUDE_CODE_OAUTH_TOKEN` (or `ANTHROPIC_API_KEY`) secret.
- `preview.yml` and `preview-deploy.yml` publish a preview of each pull request, and `publish.yml` publishes `main`.
- `.github/dependabot.yml` opens a weekly pull request when a pinned action or reusable workflow has a newer release.

## Merge checks

- `annotation-gate.yml` re-checks every workflow run on a commit when one finishes and posts one `annotation-gate` check run.
  That check fails on any error, warning or notice annotation, even when the job that wrote it passed.
- `check-merge-drops.yml` fails when a merge commit silently dropped lines either side added since the merge base.

## Example

`example.qmd` shows each case, and `div-titles.qmd` shows the titles that stay unlinked.
