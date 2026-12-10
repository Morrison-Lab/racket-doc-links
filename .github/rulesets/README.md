# Branch rulesets

Each JSON file here is a GitHub branch ruleset exported from the template's
canonical configuration. Apply them to a new repo (after creating it from
the template) with:

```sh
.github/scripts/apply-rulesets.sh                 # current repo
.github/scripts/apply-rulesets.sh owner/repo      # explicit target
```

The script is idempotent --- re-running it updates a ruleset in place when
one with the same `name` already exists, rather than creating a duplicate.
A ruleset named `protect-default-branch` (the shared base ruleset) counts as the same one.
Updating it in place renames it to the example's `name`.

Before it updates an existing ruleset, the script compares it with the file.
A ruleset that already matches is left alone.
One that differs gets a diff printed and is left unchanged unless you pass `--yes`,
because the update replaces the whole ruleset and would drop any rule or bypass
added in the GitHub UI but never exported here
([Morrison-Lab/rpt#228](https://github.com/Morrison-Lab/rpt/issues/228)).
Run without `--yes`, the script is also the drift check: it exits 0 when every
ruleset matches its file and 1 when one differs.

```sh
.github/scripts/apply-rulesets.sh --yes owner/repo   # overwrite a differing ruleset
```

Requirements:

- `gh` CLI authenticated as a repo admin (org or user). Branch rulesets
  require admin scope to create.
- `jq` available on PATH.

## What's enforced (`main.json`)

Applies to the default branch:

- **Required PR before merging** --- no direct pushes to `main`.
- **Extra approval for unattributed changes** --- the zero-approval default
  below does not cover a commit GitHub cannot attribute to an account.
- **No force-pushes, no branch deletion.**
- **Copilot code review** runs on every push and on draft PRs.
- **No mandatory approval by default** --- PRs require no approvals to merge
  (`required_approving_review_count: 0`); raise this under Settings → Rules →
  Rulesets if you want a review gate.
- **No bypass** --- nobody, admins included, can skip these rules.

## Editing the ruleset

Edit `main.json` here, then run `apply-rulesets.sh` to push the change to
the live repo. Or edit in the GitHub UI (Settings → Rules → Rulesets) and
re-export with:

```sh
# Find your ruleset ID:
gh api repos/OWNER/REPO/rulesets --jq '[.[] | {name, id}]'

# Re-export (replace RULESET_ID with the id from above):
gh api repos/OWNER/REPO/rulesets/RULESET_ID \
  | jq 'del(.id, .node_id, .source, .source_type, .created_at, .updated_at, ._links, .current_user_can_bypass)' \
  > .github/rulesets/main.json
```

The fields stripped by `jq del(...)` are server-assigned and would either
be ignored or rejected by the create/update endpoints.
