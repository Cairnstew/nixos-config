# Tier-0 Efficiency Implementation Plan — 2026-12-09

Derived from `docs/2026-12-09-efficiency-audit.md`. Scope: the four smallest,
highest-recurring-payoff items. Each phase is independently landable, verifiable, and
does not depend on a rebuild to be useful (except P3's package list, which activates on
the next switch).

Working rule for the whole plan: **one writer** (the lead) — no concurrent builders.
Stage new `.nix` files individually before any `nix` command (`git add <path>`, never
`-A`).

---

## Phase 1 — `tools/session-stats.py` + `just lens`

**Problem:** the SELF_IMPROVE efficiency lens re-derives the `opencode.db` schema every
session; the same tool has been proposed three times (2026-09-29, 2026-11-10, 2026-11-11).

**Files**
- `tools/session-stats.py` (new) — stdlib only, read-only sqlite.
- `justfile` — add `lens` recipe.

**Behaviour**
```
tools/session-stats.py [--session ID] [--db PATH] [--top N] [--pretty]
```
- Resolve the session: `--session` → `$OPENCODE_SESSION_ID` → newest `session_v2` row.
- Read `session_v2` (`cost`, `tokens_input/output/reasoning/cache_read/cache_write`,
  `agent`, `model`) and count `session_message` rows by type.
- Tool histogram from `session_message.data` → `json_each($.content)` where
  `type = 'tool'`, grouped by `name`.
- `top_commands`: normalise `cd <path> && ` / `cd <path>;` prefixes away, then take the
  first two words of each `shell` command; report the top N.
- If the session row is absent, print `{"available": false, "reason": "…"}` and exit 0
  (the lens must report "unavailable", not "zero").
- Never write; open `file:…?mode=ro`.

**Verification**
- Run against the current session and a legacy session; JSON parses with `jq`.
- `--session` for a bad id returns `available: false`, exit 0.

---

## Phase 2 — Proposal triage (`just proposals`)

**Problem:** 38 proposals, ~1 adopted, duplicates re-proposed; no list of what is open.

**Files**
- `tools/proposals.sh` (new) — parse `EFFICIENCY-PROPOSALS.md`.
- `justfile` — add `proposals [--all]` recipe.
- `EFFICIENCY-PROPOSALS.md` — add a **Status** convention line and tag the known-adopted
  and duplicate entries. No restructuring; existing text untouched.

**Behaviour**
- An entry is a `## <date> — <title>` heading; its status is the `- **Status**:` line in
  its body, defaulting to `open`.
- `just proposals` lists open entries (date + title), prints `open: N`, and warns when
  `N > 10` (the cap agreed in the audit).
- `just proposals --all` lists every entry with its status.
- `--count` prints the number only.

**Verification**
- Count matches `grep -c '^## 20'` minus adopted/stale/duplicate.
- The known-adopted entry disappears from the open list.

---

## Phase 3 — Tooling on PATH, repo devShell, `warn-dirty`

**Problem:** `shellcheck`, `shfmt`, `fd`, `unzip`, `hyperfine`, `nix-tree` are absent
from PATH and from `nix develop`; every flake command prints "Git tree is dirty".

**Files**
- `modules/home/core/tools.nix` (new) — `home.packages` with
  `fd`, `unzip`, `shellcheck`, `shfmt`, `hyperfine`, `nix-tree`.
- `modules/home/core/default.nix` — import the new file.
- `modules/home/core/meta.nix` — note the new `provides` (keep metadata honest).
- `modules/flake-parts/devshell.nix` (new) — `perSystem.devShells.default` with the
  same tools plus `nix`, `git`, `just`, `jq`, `ripgrep`, `python3`, `sqlite`, `gh`.
- `modules/nixos/nix.nix` — `settings.warn-dirty = false;` with the reproducibility
  trade-off comment.

**Verification**
- Stage the three new `.nix` files, then
  `nix eval .#nixosConfigurations.desktop.config.home-manager.users.seanc.home.packages --apply 'p: map (x: x.name) p' --json`
  contains the six tools.
- `nix eval .#devShells.x86_64-linux.default.name` resolves.
- `nix eval .#nixosConfigurations.desktop.config.nix.settings.warn-dirty` → `false`.

---

## Phase 4 — `self-improvement` skill + slim `build.md`

**Problem:** 12.3 KB of self-improvement mechanics is injected into every `build`
session; `nix-refine`/`nix-doc-audit` Phase 6 duplicate it.

**Files**
- `modules/home/opencode/skills/self-improvement.md` (new) — frontmatter + decision
  tree, lens (`just lens`), allow/deny table, helper invocation, append-only conflict
  resolution, proposal triage, exact final phrases.
- `modules/home/opencode/config.nix` — register the skill.
- `modules/home/opencode/agents/build.md` — replace the long "When SELF_IMPROVE=true"
  section with the toggle + "load the `self-improvement` skill and follow it" pointer;
  keep the machine-readable phrases the guard scans for.

**Verification**
- `nix eval` of the opencode module still resolves; the rendered skill exists in the
  home config.
- `rg -n "SELF_IMPROVE=true|no lessons this run|Self-Improve:" agents/build.md` still
  matches (the guard's contract).
- Diff `build.md` is net-negative lines.

---

## Deferred (next plan)

- R5 full recipe set: `module-eval`, `hm-opt`, `verify-live` (need real harness scripts).
- R6 GOTCHAS index/split (big mechanical move; do after P1–P4 land).
- R7 opencode DB retention (needs a verified backup; `part`/`message` drop + `VACUUM`).
- R9 `wayland-state`, R10 `disk-audit`/`build-watch`.

## Sequence and gates

1. P1 + P2 (pure scripts, no eval) → run both, show output.
2. P3 → stage new files → `nix eval` the three attrs.
3. P4 → `nix eval` the opencode module + `nix fmt --check` on touched `.nix`.
4. Only after all four: one commit series, one commit per phase.
