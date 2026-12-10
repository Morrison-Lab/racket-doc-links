# racket-doc-links

A [Quarto](https://quarto.org/) extension that links each Racket name in a page to its definition in the [Racket documentation](https://docs.racket-lang.org/),
the way Quarto's [`code-link`](https://quarto.org/docs/output-formats/html-code.html#code-linking) option links R functions to their help pages.

- Inline code that names a Racket binding, such as `map`, or starts a form with one, such as `(map f L)`, becomes a link to that binding's entry in the Racket Reference.
  This works in every output format, PDF included.
- In HTML, each name in a `racket` code block links to its entry too, without changing the code's highlighting.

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

Highlighted code cannot hold pandoc links, so for code blocks the filter writes only the links that page needs into a JSON `<script>` tag,
and `racket-doc-links.js` wraps the matching names in links when the page loads.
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

`example.qmd` shows each case.
