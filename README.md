# Quarto Extension Template

A template repository for creating [Quarto](https://quarto.org/) extensions.

## Using This Template

1. Click **"Use this template"** on GitHub to create a new repository from this template.
2. Rename the `_extensions/myextension/` directory to match your extension name.
3. Update `_extensions/myextension/_extension.yml` with your extension's name, author, and version.
4. Replace `_extensions/myextension/myextension.lua` with your extension's Lua code.
5. Update `example.qmd` to demonstrate your extension's usage.
6. Update this `README.md` to describe your extension.

## Repository Structure

```text
.
├── _extensions/
│   └── myextension/          # Rename to your extension name
│       ├── _extension.yml    # Extension metadata
│       └── myextension.lua   # Extension implementation
├── example.qmd               # Example document demonstrating the extension
├── _quarto.yml               # Quarto project settings
└── README.md
```

## Continuous integration

- `check-repo-hygiene.yml` runs gha's repository-hygiene suite on every push to `main` and every pull request: junk files, committed secrets, non-standard characters, new line breaks, typos, and YAML, workflow and Markdown lint.
  See the [gha documentation](https://github.com/Morrison-Lab/gha#readme) for the inputs that turn each check off or tune it.
- `claude.yml` answers `@claude` mentions from trusted users, and `claude-code-review.yml` reviews each pull request.
  Both need the `CLAUDE_CODE_OAUTH_TOKEN` (or `ANTHROPIC_API_KEY`) secret.
- `preview.yml` and `preview-deploy.yml` publish a preview of each pull request, and `publish.yml` publishes `main`.
- `.github/dependabot.yml` opens a weekly pull request when a pinned action or reusable workflow has a newer release.

## Installation

Once published, users can install your extension with:

```bash
quarto add username/repo-name
```

## Usage

Enable your extension's shortcode in the document YAML front matter:

```yaml
shortcodes:
  - _extensions/myextension/myextension.lua
```

Then use the shortcode in your document:

```markdown
{{< myextension >}}
```

## Merge checks

- `annotation-gate.yml` re-checks every workflow run on a commit when one finishes and posts one `annotation-gate` check run.
  That check fails on any error, warning or notice annotation, even when the job that wrote it passed.
- `check-merge-drops.yml` fails when a merge commit silently dropped lines either side added since the merge base.

## Resources

- [Quarto Extensions Documentation](https://quarto.org/docs/extensions/)
- [Creating Quarto Shortcodes](https://quarto.org/docs/extensions/shortcodes.html)
- [Quarto Lua API Reference](https://quarto.org/docs/extensions/lua-api.html)
