# Efficiency & Development Audit — 2026-12-09

Scope: features the nixos-config repo itself could add to speed up agent/development
work — with a focus on the self-improvement / opencode tooling, since that is where the
repo already invests the most machinery.

Method: read the guidance + tooling (`AGENTS.md`, `GOTCHAS.md`,
`EFFICIENCY-PROPOSALS.md`, `tools/`, `modules/home/opencode/`), inspected the live
`~/.local/share/opencode/opencode.db` (30-day tool-call and commit statistics), and
measured the local dev loop (one warm host evaluation, PATH coverage, artifact sizes).
Every number below is from this run; reproduce with the commands in the appendix.

---

## TL;DR

1. **The self-improvement loop runs, but almost nothing it proposes gets built.**
   38 proposals in `EFFICIENCY-PROPOSALS.md`, 39 marked "NOT built this session", and
   ~1 clearly adopted (the `git-commit-push` command). Meanwhile **125 of 285 commits in
   the last 30 days (44%) are `Self-Improve:` commits** and `GOTCHAS.md` gained 106
   commits in the same window. The loop is high-volume, low-conversion.
2. **The loop's own meta-cost is still paid every session.** The efficiency-lens query
   has been re-proposed three times (`2026-09-29`, `2026-11-10`, `2026-11-11`) and
   `tools/session-stats.py` still does not exist. `sqlite3` is now on PATH, so the
   blocker is adoption, not capability.
3. **The always-loaded context is bloated.** `agents/build.md` is 12.3 KB loaded into
   every `build` session; `GOTCHAS.md` is **622 KB / 455 entries** in one flat file with
   no topic headings. The "Required Reading" advice and "check GOTCHAS first" habit are
   expensive at that size (≈150 k tokens to read whole).
4. **The opencode DB is 2.29 GB, and ~1.05 GB of it is dead.** The legacy `part`
   (751 MB) and `message` (299 MB) tables stopped being written on 2026-11-02; live data
   is `session_message`/`session_v2`. Nothing drops the legacy tables.
5. **The repo dev loop has no real devShell and is missing basic tools.** `nix develop`
   gives `jq`, `just`, `nixpkgs-fmt` — no `shellcheck`, `shfmt`, `fd`, `unzip`, `act`,
   `nix-tree`, `nom`, `hyperfine`. A warm host eval is **33.6 s**, so every ad-hoc
   "check one option / one module" is expensive and there is no batching recipe.
6. **Shell round-trips dominate agent work:** 23,395 `shell` calls vs 32,854 total tool
   calls in 30 days (71%), across 238 sessions (~98 shell calls/session). Bundling
   repeated shell sequences into a tool/recipe is the single highest-leverage class of
   feature.

---

## Findings

### F1 — The proposal log is a graveyard (highest-leverage systemic issue)

- `EFFICIENCY-PROPOSALS.md`: **38 proposals**; only the 2026-09-22 one-shot
  `git-commit` command maps to a shipped artifact (`commands/git-commit-push.md`).
  Spot checks for `session-stats`, `disk-audit`, `resolve-log-conflict`,
  `wayland-state`, `oclog`, `hf-pin`, `module-eval`, `verify-live`, `oc-bench`,
  `git-preflight`, `gcp-can`, `colibri-run`, `pz-trace`, `local-llm-fit`,
  `shellcheck`, `build-watch` find **no implementation**.
- Duplicate re-proposals are already happening (`module-eval` 2026-10-05 + 2026-10-08;
  `session-stats` 2026-11-10 + 2026-11-11; `theme-probe` re-confirmed).
- The file has no status field, no owner, no cap on open entries, and no step that
  closes or supersedes one. Append-only plus "never build in-session" means the log can
  only grow.
- Meanwhile the checkpoint is very active: 125/285 commits in 30 days are
  `Self-Improve:`. The generator is healthy; the consumer does not exist.

**Feature:** a proposal **triage/adoption loop** — see R1.

### F2 — The lens itself is the most-repeated unbuilt thing

- Three proposals ask for the same fixed query set (`session_v2` + `session_message`,
  plus per-tool histogram) with a `--session` override.
- Current cost: every SELF_IMPROVE pass re-derives table names and JSON paths.
  `GOTCHAS.md` has entries for the stale `session`/`part` tables
  (`GOTCHAS.md:2740`, `:1247`, `:1135`), which is documentation compensating for a
  missing tool.
- `sqlite3` is now on PATH (`/etc/profiles/per-user/seanc/bin/sqlite3`), and Python's
  stdlib `sqlite3` always was — so this is ~40 lines away.

**Feature:** `tools/session-stats.py` + `just lens` — see R2.

### F3 — Always-loaded context is oversized

- `agents/build.md`: 213 lines / 12,333 bytes, injected as the `build` prompt on every
  session — most of it is the self-improvement mechanics (allow-list, helper usage,
  lens, decision tree).
- `GOTCHAS.md`: 622,314 bytes / 455 bold-title entries / only 6 `#` headings; 19 new
  entries in Dec and 96 in Nov. There is no per-domain split and no index, so the only
  usable access path is `grep`.
- `AGENTS.md` (38 KB) and `HEATMAP.md` (56 KB) are acceptable but add up.

**Features:** move checkpoint mechanics into a loaded-on-demand **skill** (R3) and give
GOTCHAS a topic index/split (R6).

### F4 — `opencode.db` has ~1 GB of dead legacy data

```
session_message  1028 MB   (live, written through 2026-12-09)
part              751 MB   (last write 2026-11-02)
message           299 MB   (last write 2026-11-02)
part_* indexes     42 MB
kv                 13 MB
```

`part`/`message` stopped being written on 2026-11-02 (the V2 storage migration) and are
only kept as fallback. The DB file is 2.29 GB; `PRAGMA freelist_count` is small, so the
space is live rows, not free pages. Dropping the two legacy tables (after a backup) and
`VACUUM` should reclaim roughly **1 GB** and make every lens query touch less I/O.

**Feature:** a retention/compaction job + backup — see R7.

### F5 — No devShell, missing everyday tools

`nix develop --command` in this repo provides `jq`, `just`, `nixpkgs-fmt` only:

```
shellcheck=no shfmt=no fd=no unzip=no jq=yes just=yes nixpkgs-fmt=yes
```

The `2026-09-29` proposal to put tooling on the profile and the `2026-10-03`
shellcheck/shfmt proposal are both unbuilt. `unzip` being absent is a recurring trap
(several GOTCHAS entries use `python3 zipfile` instead). `fd` and `rg` are the two
search tools, and `fd` is absent.

**Feature:** one always-on tool block + a repo `devShells.default` — see R4.

### F6 — Every check pays a full evaluation; nothing batches them

- Warm `nix eval .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath`
  took **33.6 s** (user 18.6 s, sys 2.4 s).
- The DB shows repeated `nix eval` clusters for option/module checks (the `hm-opt`,
  `module-eval`, `theme-probe` proposals all measured 16–31% of bash calls in their
  sessions). `justfile` has `check`/`fmt` but no `eval <host>`, no `module-eval`,
  no `hm-opt`, no scoped `nixtest <suite>`.

**Feature:** a small set of `just` recipes that batch the common verify loops — see R5.

### F7 — The repo optimizes itself, but most agent work is elsewhere

Top shell-command prefixes in 30 days are dominated by other checkouts (Obsidian
coursework, `story-gen`, `magic-v2`, `python-tofu`, `nixos-projectzomboid-servers`).
nixos-config-specific calls are a minority; the dominant repeated shapes are
`cd <other-repo> && python3 - <<'PY' …` heredocs, `ssh server …`, and `nix develop -c`.

Implication: repo-local features that are only about this flake have a ceiling. The
generic, cross-repo wins are: tool availability on PATH (F5), a bounded log/DB helper
(F2/R7), and env-independent recipes (R5). Project-specific helpers (`pz-trace`,
`hf-pin`, `st-add-extension`, ComfyUI) belong in those repos' own `.opencode/` per the
AGENTS.md rule, not here.

---

## Recommended features (ranked)

Effort: S ≈ <1 h, M ≈ half day, L ≈ multi-session. Payoff is per-session recurring.

| # | Feature | Effort | Why (evidence) |
|---|---------|--------|----------------|
| R1 | **Proposal triage**: add `Status:` (open/adopted/stale) to each entry, a `just proposals` open-list, cap open proposals (≈8–10), and require each checkpoint to either adopt one or mark one stale | S | 38 proposals, ~1 adopted; 44% of commits are self-improve (F1) |
| R2 | **`tools/session-stats.py` + `just lens`**: one JSON per session (`cost`, `tokens_*`, per-tool histogram) from `session_v2`/`session_message`, `--session`, python3 fallback | S | proposed 3×; `sqlite3` present (F2) |
| R3 | **`self-improvement` skill**: move the checkpoint mechanics out of `build.md` into a skill loaded only at checkpoint time; one source of truth for `build`, `researcher`, `nix-refine`, `nix-doc-audit` Phase 6 | S–M | 12.3 KB always-loaded; 3 call sites (F3) |
| R4 | **Tooling block + devShell**: `fd`, `unzip`, `shellcheck`, `shfmt`, `nix-tree`, `hyperfine` on the profile; `devShells.default` for the repo; `warn-dirty = false` | S | missing tools measured (F5); 622 KB log/grep evidence |
| R5 | **`just` recipes**: `eval <host>`, `fmt-check`, `nixtest <suite>` (skip-regex wrapper), `module-eval <module>`, `hm-opt <host> <opt>`, `verify-live <host> <unit…>` | M | 33.6 s per eval; 16–31% of bash in measured sessions (F6) |
| R6 | **GOTCHAS index/split**: add `##` domain headings + generated TOC, or split into `gotchas/{nix,hyprland,opencode,secrets,...}.md` behind a stub; add `just gotcha <re>` | M | 622 KB / 455 entries / 6 headings (F3) |
| R7 | **opencode DB retention**: backup, drop legacy `part`/`message`, archive `session_message` older than N days, `VACUUM`; monthly timer | S–M | 1.05 GB dead since 2026-11-02 (F4) |
| R8 | **`oclog` bounded wrapper**: `rg --max-count` + time window + boilerplate collapse for `opencode.log` | S | still proposed; log is 805 KB now (rotated), so low urgency — do it when it grows again |
| R9 | **`wayland-state` helper**: one call returning monitors+workspaces+clients with `env -u LD_LIBRARY_PATH` baked in | S–M | 53% of bash calls in the measured Hyprland sessions |
| R10 | **`disk-audit` + `build-watch`**: one read-only disk table; blocking long-build mode | M | 88 `sleep` calls/30 d; `/` at 81% full; `.cache/opencode` 285 MB |
| R11 | **Test the self-improve machinery**: nixtest cases for `tools/self-improve-commit.sh` (allow/deny, append-only, evidence) and the guard's marker scan | S–M | load-bearing tooling with no tests |

### Suggested sequence

1. **Week 1 (Tier 0):** R2 → R1 → R4. These are small, directly reduce per-session
   cost, and make the proposal log actionable.
2. **Week 2:** R3 (extract the skill, shrink `build.md`) → R5 (the two or three recipes
   actually used most: `eval`, `nixtest`, `module-eval`).
3. **Week 3:** R7 (DB retention, after a verified backup) → R6 (index first, split
   later).
4. **Later / on demand:** R8–R11.

---

## The "self-improvement opencode skill" (R3) — concrete design

The idea you remembered is the right one, and it is currently the largest
always-loaded cost. Sketch:

`modules/home/opencode/skills/self-improvement.md`

- Frontmatter `description:` triggers on "self-improve", "checkpoint", "efficiency
  lens", "proposal", "RUN LOG".
- Body sections:
  1. **Decision tree** — task lesson vs guidance lesson vs efficiency proposal;
     record-only vs self-apply.
  2. **Lens queries** — the exact `session_v2`/`session_message` SQL (or simply
     `just lens`), with "empty `part` = not flushed, not zero".
  3. **Allow/deny lists** — table mirroring `tools/self-improve-commit.sh`, and the
     reminder that the helper, not `git commit`, is the only path.
  4. **Helper invocation** — exact `--file/--commit-trailer/--evidence` examples.
  5. **Append-only conflict resolution** — the "keep HEAD, re-append local block"
     recipe (still an unbuilt proposal at 2026-11-12).
  6. **Proposal triage** — check `EFFICIENCY-PROPOSALS.md` first, one proposal max per
     session, mark stale/adopted, respect the open cap.
- `agents/build.md` then keeps only: the SELF_IMPROVE toggle + "load the
  `self-improvement` skill and follow it" + the auto-push/public warning.
- The guard is unaffected: it scans the final assistant message for
  `no lessons this run` / `self-improve:` markers, which the skill still requires.

Payoff: ~10 KB removed from every `build` prompt, one shared definition for all four
call sites, and the lens becomes a one-line tool call instead of a schema hunt.

---

## What NOT to build (avoid the proposal-file's own failure mode)

- **A new agent / promoter / queue.** The 2026-09-12 decommission was right; R1–R3
  add no process, they only make existing output actionable.
- **Project-specific helpers in this repo.** `hf-pin`, `comfyui-workflow`, `pz-trace`,
  `st-add-extension` belong in their project repos' `.opencode/` (AGENTS.md §11 rule).
- **Speculative abstractions.** Don't build `oc-bench`/`local-llm-fit`/`colibri-run`
  until the model-benchmarking work actually resumes; they are one-off session shapes,
  not repo workflows.
- **A GOTCHAS rewrite.** Index + headings first; split only if indexing proves
  insufficient.

---

## Appendix — measurements and repro

```bash
# 30-day tool-call and command mix
DB=~/.local/share/opencode/opencode.db
sqlite3 $DB "select json_extract(v.value,'\$.name') tool, count(*)
  from session_message m, json_each(m.data,'\$.content') v
  where m.type='assistant' and json_extract(v.value,'\$.type')='tool'
    and m.time_created > (strftime('%s','now')-30*86400)*1000
  group by tool order by 2 desc;"

# DB size per table (bytes → MB via /1048576)
sqlite3 $DB "select name, sum(pgsize)/1048576 mb from dbstat group by name order by mb desc;"
sqlite3 $DB "select 'part', datetime(max(time_created)/1000,'unixepoch') from part;"

# Commit mix
git log --since='30 days ago' --format='%s' | sed 's/].*/]/' | sort | uniq -c | sort -rn

# Warm host eval
time nix eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath

# Devshell tool coverage
nix develop --command bash -c 'for t in shellcheck shfmt fd unzip; do command -v $t; done'
```

Measured on desktop, 2026-12-09: 238 sessions / 32,854 tool calls / 23,395 `shell`
calls in 30 d; 285 commits, 125 `Self-Improve:`; GOTCHAS 622,314 B / 455 entries;
opencode.db 2.29 GB; host eval 33.6 s.
