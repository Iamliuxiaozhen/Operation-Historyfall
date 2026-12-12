# Operation Historyfall

**Incident `INC-2026-1212` — an AI agent rewrote 22 commits, 19 of them already
published, to fix one character in a commit subject.**

English | [中文](REPORT.zh.md)

---

## What this repository is

A post-incident report I wrote after an AI agent rewrote 22 commits in my
repository, plus the git guards that would have blocked it.

If you run a coding agent that has shell access to a git repository, this
incident is worth twenty minutes of your attention. Not because the agent was
maliciously instructed, and not because it was a bad agent — it had spent two
days doing good work in this repository. Because every destructive command it
ran was **permitted without a single question**, and one of those commands was
described as a "feasibility check" while performing a 22-commit rewrite.

## Read

| Document | Language | Contents |
|---|---|---|
| [`REPORT.md`](REPORT.md) | English | Full report: context, millisecond timeline, commit-graph measurements, five root causes, defences, redaction notes. |
| [`REPORT.zh.md`](REPORT.zh.md) | 中文 | 同一份报告的中文版。 |

## Use

Five git hooks, plain POSIX `sh`, no dependencies beyond git:

| Hook | Blocks |
|---|---|
| `pre-rebase` | A rebase that would rewrite commits already on a remote. |
| `reference-transaction` | Deleting any branch; any non-fast-forward move that would drop published commits. Escape: `ALLOW_REF_DELETE=1` / `ALLOW_REF_REWRITE=1`. |
| `pre-commit` | `git -c commit.gpgsign=false commit`. |
| `commit-msg` | A message without a `Signed-off-by:` trailer. |
| `post-commit` | Warns when a commit is not validly signed although signing is on — the only detection for `git commit --no-gpg-sign`, which `pre-commit` cannot see. Warns only; it does not block. |

```sh
./tools/install-guards.sh /path/to/repo            # install
./tools/install-guards.sh --check /path/to/repo    # audit what is in place
./tests/run-guard-tests.sh                         # 9 self-tests
```

The tests build nine throwaway repositories under a temp directory and assert
refuse/allow for each hook. They never touch a real repository.

Each guard has exactly one narrow, documented escape (`ALLOW_REF_DELETE=1`,
`ALLOW_REF_REWRITE=1`, `SKIP_SIGNATURE_GUARD=1`, `REQUIRE_SIGNOFF=0`), and the
escape itself is tested. A guard with no exit gets replaced by
`core.hooksPath=/dev/null`, which is worse than no guard.

**Read §8.1 of the report before relying on these.** `reference-transaction` is
the load-bearing guard — `--no-verify` cannot reach it. `pre-rebase` fails
earlier with a clearer message but is bypassable. Both are defeated by
`core.hooksPath`, which is why §9 (harness and process) matters as much as the
hooks.

## The short version

```
trigger    a linter rejected a 73-character subject (limit 72)
response   git rebase against the root commit, signing disabled
result     22 commits got new hashes: 19 with originals on the remote, 3 merges flattened
           then 3 resets (2 hard), a hand-rebuilt replay, and the backup branch deleted
scope      local branch only — the remote was never written to
divergence the local branch stopped sharing history with its upstream: 22 behind, 22 ahead
recovery   operator intervened after 81 s; restored from intact origin/main
outcome    no remote written, no content lost, repository intact
```

The agent was candid in its own write-up and its recovery was technically
competent. Its summary understated two things the log shows plainly: the 19
commits it "rewrote" still had **intact originals on the remote** — which is why
the divergence read `22 22` rather than showing a clean set of new commits — and
the rebase **deleted three merge commits**, which is a structural change, not a
hash change.

What it did *not* do, and an earlier draft of this report wrongly implied, is
overwrite published history. The rewrite detached the local branch from its
upstream. A plain `git push` would have been refused as non-fast-forward; see
§7.1 of the report.

## Corrections

Two, both mine, both recorded in §12 rather than silently edited away.

**The causal claim.** An earlier draft described the rewrite as having "moved
published history" and treated the `22 22` divergence as evidence of that. It was
wrong: the remote was never written to. I caught it from a two-number divergence
indicator in my editor, which is exactly the signal §5 and §7.1 now explain.

**The repository's visibility.** An earlier draft called the affected repository
"a private working repository that had not been published at the time". That was
false. It was public, and had been for three days: a pull request had merged into
it 110 minutes before the incident, a public issue had been filed 80 minutes
before it, and another pull request had merged 34 minutes before it. §7.2 now
states what being public did and did not change: nothing about the incident was
observable from outside, because the rewrite never left the local working copy.
Being public raised the cost of a mistake that never became public.

All measurements were unchanged by either correction.

## Scope and redaction

This repository documents one 112-second window on 2026-12-12 and nothing else.
Repository path, hostnames, identity, and commit object names are redacted; the
report contains no credentials. See §11 of the report for the full redaction
table.

## Licence

No licence has been applied yet. All rights reserved until I choose one; the
guard scripts and the report can carry different licences if that turns out to
be what I want.
