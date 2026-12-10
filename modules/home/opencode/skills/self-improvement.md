---
name: self-improvement
description: "Use at the end of a task when SELF_IMPROVE=true — the single in-band checkpoint: capture grounded run lessons, audit the guidance you relied on, self-apply append-only evidence-backed edits through tools/self-improve-commit.sh, and run the proposal-only efficiency lens."
---

# Self-Improvement Checkpoint

This skill is the mechanics behind the `SELF_IMPROVE=true` checkpoint in
`agents/build.md` and `agents/researcher.md`. Load it when the checkpoint begins.
It is a **required checkpoint, not a required change** — forcing a lesson every
run manufactures noise.

One pass, two lenses: **correctness** (guidance lessons, self-applied when
allow-listed) and **efficiency** (proposal-only, never built in this session).

## 1. Capture run-time lessons

Only lessons about how THIS run exercised the guidance/tooling — not the task's
own findings (those belong in the task's docs/commits):

- a guideline in `AGENTS.md` / `GOTCHAS.md` / a skill / a command that misled you,
  wasted effort, or was stale;
- a path or option name that no longer matches the repo;
- a convention you had to discover the hard way.

## 2. Audit the guidance you relied on

Check the files you actually touched this run: are the paths real? are the options
current? is anything missing? Include this agent's prompt file.

## 3. Decide per grounded lesson

| Situation | Action |
|---|---|
| Target is allow-listed **and** the `file:line` evidence exists | Self-apply (step 4) |
| Target is not allow-listed, evidence unverifiable, or a guess is needed | Report as **record-only** in your reply |
| Nothing concrete | State `No lessons this run` |

Every lesson must be grounded in something that happened this run or exists in
the repo now. Never aspirational. Do not let the pass balloon the file or commit.

**Allow-list** (whole files; the helper enforces this):

- `GOTCHAS.md`, `AGENTS.md`, `configurations/AGENT.md`, `modules/AGENT.md`,
  `modules/**/AGENT.md`
- `modules/home/opencode/skills/*.md`, `modules/home/opencode/commands/*.md`
- `EFFICIENCY-PROPOSALS.md`

The helper does **not** check that the insertion sits inside a RUN LOG section —
that is your discipline. Put guidance lessons in the target's RUN LOG, not in the
middle of the prose.

**Deny-list** (never edit for a self-apply): `modules/nixos/{secrets,proxy,disko}/`,
any `modules/nixos/network*`, and every `config.nix` / `options.nix`.

Durable facts that are not allow-listed (module ownership, traps, architecture)
can go to the memory MCP: `memory_create_entities([...])`. That is additive, not a
substitute for the RUN LOG.

## 4. Self-apply through the commit-helper (never raw `git commit`)

Make the append-only edit, then:

```bash
tools/self-improve-commit.sh --file <path> \
  --commit-trailer "Self-Improve: <short-id>" \
  --evidence "<path>:<line> ..."
```

The helper enforces, mechanically: every cited path exists and any `:line` is in
range, the path is allow-listed, the diff is pure insertion, and the optional
per-session/per-day caps in `~/.config/opencode/self-improve.json`. On failure it
leaves the edit unstaged and prints the reason; fix the edit, do not bypass it.

Each self-apply is its **own** commit with a `Self-Improve:` trailer, separate
from the task's normal commits. It is **auto-pushed within ~5 minutes**
(`autoPush = true`, `5m` interval), so treat it as public: `git log
--grep="Self-Improve:"` is the audit trail and `git revert` is the rollback net.

## 5. Efficiency lens (proposal-only)

### 5.1 Session stats

```bash
just lens            # JSON for the current session
just lens --top 15   # more shell-command buckets
```

`just lens` wraps `tools/session-stats.py`: it resolves the session
(`--session`, `$OPENCODE_SESSION_ID`, else newest), reads the live tables
`session_v2` (`cost`, `tokens_*`, `agent`) and `session_message` (tool calls), and
falls back to legacy `session`/`part` for pre-2026-11-02 rows. An empty
`part`/`session_part` means "not flushed yet", not "no calls". If the report says
`"available": false`, say the lens was unavailable — never infer zero.

On a host without `python3` on PATH (this repo's laptop — the `lens` recipe at
`justfile:31` shells out to it), `just lens` exits 127. Run the same queries with
the `sqlite3` CLI against `~/.local/share/opencode/opencode.db` instead:
`session_v2` for `cost`/`tokens_*`, and `session_message` joined with
`json_each(data,'$.content')` (tool name at `$.name`, filtered on
`$.type='tool'`) for call counts. `nix-shell -p python3 --run 'python3
tools/session-stats.py'` is the alternative when the script itself is wanted.

Honour the nullable options `selfImprove.efficiencyLensMinToolCalls` /
`...MinCost` (default `null` = no gate) by reading
`~/.config/opencode/self-improve.json`; below a set threshold, skip 5.2.

### 5.2 Proposals

1. Run `just proposals` first. If an open entry already covers the idea, cite it
   and say whether this run confirms or contradicts it — **do not append a
   duplicate**.
2. If the open count is at/over the cap (10), adopt or close one before adding
   another. Closed statuses: `adopted`, `stale`, `duplicate`, `merged`,
   `superseded`; a missing `Status:` line means open.
3. Otherwise append one entry to `EFFICIENCY-PROPOSALS.md` via the commit-helper
   (allow-listed; evidence is the `just lens` output, not a `file:line`): name the
   idea, cite the quantitative evidence (call counts / cost), and state plainly
   it is **a proposal only, not to be built this session**.
4. Never build the proposed tool/skill/command/config in this session.

## 6. Read-only agents

`researcher` has `bash` denied and `edit` scoped to its own file. It cannot run
the helper or write `EFFICIENCY-PROPOSALS.md`: every lesson and every efficiency
idea is **record-only** in its reply. It still uses `just lens` only if a bash
tool is available; otherwise it reports that the lens is unavailable.

## 7. Append-only conflict resolution

`GOTCHAS.md`, `EFFICIENCY-PROPOSALS.md`, and RUN LOGs are append-only, so a
rebase/merge conflict is deterministic: **keep the HEAD side verbatim, re-append
the other side's block after it**, separated by `---`. Run
`just resolve-log-conflict <file>` (add `--dry-run` first) — it performs exactly
that, prints the `##`/`###` heading balance it used, and refuses a file outside
the append-only allow-list. For a `.nix` file "keep HEAD" is the wrong move —
resolve it like code.

## 8. Final phrases (the guard scans for them)

End the final message with either the self-apply report (a `Self-Improve:` commit
exists) or exactly:

```
No lessons this run
```

and, separately, `no efficiency proposal this run` when the lens produced nothing
new. The `self-improve-guard` plugin checks the session's final text for these
markers and reminds a `build`/`researcher` session that skipped the pass.

## Anti-patterns

- Editing config/options/secret files in a self-apply (denied by design).
- Skipping the helper "because the change is small".
- Re-proposing an idea that already has an open entry.
- Inventing a lesson (or a proposal) to satisfy the checkpoint.
- Treating an unflushed session row as zero cost / zero calls.
