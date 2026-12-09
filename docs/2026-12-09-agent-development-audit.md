# Agent & Development Tooling Audit — 2026-12-09 (follow-up)

Scope: structural, hardening, modularity and speed improvements to the repo's
**development / agent-development / agent-usage** surfaces — `modules/home/opencode/`,
the MCP registry, `tools/`, `justfile`, CI, and the NixOS module graph that every eval
pays for. This is the follow-up to `docs/2026-12-09-efficiency-audit.md`, which was
written the same day; several of its findings have since been implemented (see §1).

Method: read the guidance and tooling, inventoried the live opencode config
(`~/.config/opencode/home-manager.json`) and process table, queried
`~/.local/share/opencode/opencode.db` for 14/30-day tool-call data, and re-measured the
local dev loop. Every number below is from this run; repro commands are in §8.

> **Status:** audit only. Nothing in §5 is implemented by this commit. Items that need a
> new tool are proposal-only per `AGENTS.md` §11.4.

---

## 0. TL;DR

1. **The agent tool surface is ~195 tools, and ~175 of them are MCP tools that are
   effectively unused (one `fetch` call in 30 days).** Sixteen MCP servers are spawned
   eagerly for every opencode session (39 MCP-related processes, **2.56 GiB RSS**,
   three live `npx -y` fetches), on every host, for every agent. This is the single
   largest agent-usage cost in the repo.
2. **Two tool-registration layers disagree.** `programs.mcp.servers` (11 servers) and
   `my.programs.opencode.mcp` (8 servers, overlapping `github`/`memory`) both feed the
   same config, and `.opencode/tools/{nix-eval,nix-hosts}.ts` are stale duplicates of
   `modules/home/opencode/tools/*` (different implementations, one without the cgroup
   cap). Source of truth is ambiguous.
3. **Hardening gaps are concrete and cheap to close:** shell injection in three agent
   tools (`just`, `nix-eval`, `ci-monitor`), global read access to `/run/agenix/**`,
   API keys passed on the `jq` command line and a 0644 window on `auth.json`,
   unauthenticated-by-default `opencode-web`, and no systemd sandboxing on that
   network-facing service.
4. **CI duplicates itself and misses the paths that matter.** 14 workflows / 6+ copies
   of the eval matrix; `home-modules` never gates a host eval; `oracle` is in no
   workflow; `nix flake check` is disabled in all of them (it passes locally today);
   `merge-per-host.yml` pushes to `master` with only `nix build --dry-run`.
5. **Dev-loop speed is dominated by one shape:** **507 `nix eval` shell calls in 30
   days** in this repo's sessions (~11% of all shell calls), mostly single option
   lookups at ~20 s each. A repeatable `--option` on `module-eval` (one eval, N paths)
   is the cheapest fix.

---

## 1. Already fixed since the morning audit (do not re-propose)

Verified present and working:

| Morning finding | Current state |
|---|---|
| F1 proposals are a graveyard | `- **Status**:` convention + `just proposals`; **1 open** (cap 10), most entries adopted/moved |
| F2 lens re-derives the schema | `tools/session-stats.py` + `just lens` |
| F3 `build.md` oversized | 8.5 KB with a pointer to `skills/self-improvement.md` |
| F4 1 GB dead DB tables | `tools/opencode-db-maintenance.sh` + `just db-maintenance` |
| F5 no devShell / missing tools | `modules/flake-parts/devshell.nix` + `modules/home/core/tools.nix` |
| F6 nothing batches checks | `just module-eval`, `eval`, `nixtest-only`, `verify-live`, `gotcha`, … |

The morning audit's **F1/F5 numbers and "suggested sequence" are now historical**. Treat
that file as a snapshot; check `just proposals` before acting on it.

---

## 2. Agent usage: the MCP surface is the dominant cost

### Evidence

- Live config (`~/.config/opencode/home-manager.json`) registers 10 servers from
  `programs.mcp.servers` (`better-email`, `fetch`, `filesystem`, `github`,
  `google-calendar`, `memory`, `nixos`, `playwright`, `sequential-thinking`, `time`)
  plus 8 from `my.programs.opencode.mcp` (`apify`, `diagrams`, `github`, `memory`,
  `modrinth`, `nix-graph`, `pdf-mcp`, `steam`), with `github`/`memory` in both.
- The live tool catalog for this session exposes **~195 tools**; ~175 come from 16 MCP
  servers (GitHub alone exposes 49). Built-ins + repo tools are ~20.
- **30-day tool histogram in this repo's sessions: one MCP call** (the `fetch` server,
  once). All-time usage confirms the tools *can* work
  (`github_search_code` 195, `nixos_nix` 283, `modrinth_*` 485) — they are simply idle
  in the current workflow.
- Process table at audit time: **39 MCP-related processes, 2.56 GiB total RSS across
  the three running opencode servers** (the count includes a couple of servers owned by
  other sessions), including Chromium for `playwright`, two `pdf-mcp` venvs,
  `mcp-nixos`, `diagrams`, `time`, `fetch`, `steam-mcp`, `google-calendar-mcp`,
  `better-email-mcp`.
- Three servers are fetched with `npx -y` at session start (`@praeses/steam-mcp`,
  `@n24q02m/better-email-mcp`, `@cocal/google-calendar-mcp`) — network + unpinned
  supply chain on every spawn.
- Registration is global: `modules/nixos/homeManager/config.nix:75-140` declares the
  registry, `:158` sets `enableMcpIntegration` `mkDefault true`, and `:142` sets
  `my.programs.opencode.enable` `mkDefault true`, so **all six hosts** get all servers.
  `modules/home/opencode/config.nix:589-668` adds the second layer.

### Why it matters

Every session pays the tool-schema tokens, the process memory, the spawn latency and
the supply-chain surface — even a `minimal`/`wsl` host that only runs `just`. The
credentialed servers (`github` PAT with write scope, Gmail, Google Calendar) are also
reachable from the `researcher` agent, which has `webfetch = "allow"`: a page can
instruct it to call `github_*`/`better-email_*`. That is an indirect prompt-injection
path with real credentials.

### Fix

- Make the registry **opt-in per profile**: a `my.programs.opencode.mcpPreset`
  (`minimal` | `research` | `full`) or per-host `mcp.*.enabled` overrides. Default
  `minimal` = `nix-graph` + `pdf-mcp` (the two this repo actually uses); `steam`,
  `apify`, `playwright`, `calendar`, `email`, `time`, `sequential-thinking`,
  `filesystem`, `fetch` move to the profile/host that needs them.
- Collapse the two layers to one source of truth (the `programs.mcp.servers` registry)
  and delete the duplicated `github`/`memory` definitions.
- Deny credentialed MCP tools on read-only agents using the existing
  `permission.tools` option (`options.nix:113-124`, converted at
  `config.nix:258-280`): e.g. `tools = { github = "deny"; better-email = "deny";
  google-calendar = "deny"; }` for `scout`, `planner`, `reviewer`, `researcher`,
  `explore`, `plan`.
- Pin the `npx -y` servers by store path (or drop them).

---

## 3. Hardening

Ranked by exploitability × blast radius. All citations verified in this tree.

| # | Finding | Evidence | Fix |
|---|---|---|---|
| H1 | **Shell injection in the `just` tool** — `action`/`arguments` are interpolated into an `execSync` shell string, bypassing per-agent bash permissions | `modules/home/opencode/tools/just.ts:29-35` | `execFileSync("just", [action, ...args])` + validate `action` |
| H2 | **Shell injection in `nix-eval`** — attr path and `PWD` are unquoted; the "dangerous operation" blocklist is bypassable (`builtins.getAttr "readFile" builtins`) and `--expr` is impure | `modules/home/opencode/tools/nix-eval.ts:77-98` | argv exec, validate `attr`, drop/`--pure-eval` the `expr` path |
| H3 | **`ci-monitor` interpolates `repo`/`branch`/`run_id`** from git metadata into `gh` shell strings | `modules/home/opencode/tools/ci-monitor.ts:10,20,42,68,88` | `execFileSync("gh", [...])`, validate `owner/repo`, digits for ids |
| H4 | **Every agent may read `/run/agenix/**`** — the global `external_directory` allow-list includes the decrypted-secret tree | `modules/home/opencode/config.nix:351-369` (line 359) | remove it; add an explicit `deny` rule, allow only the specific files a tool needs |
| H5 | **API keys on the `jq` command line and a 0644 window on `auth.json`** — `--arg key "$key_value"` is visible in `/proc/<pid>/cmdline`; the file is created under the default umask and only `chmod 600`d at the end | `modules/home/opencode/config.nix:441-472` (jq at 460-467, chmod at 471) | `umask 077`, pass keys via stdin (`jq --rawfile`/`@base64`), `chmod` the tmp file before `mv` |
| H6 | **`opencode-web` never requires auth** — `tailnetServe.enable` defaults true, `passwordFile` defaults null, and the guard is a `warnings` entry | `modules/nixos/opencode-web/options.nix:99-109,215-218`; `tests.nix:59-61` | assertion: `!(tailnetServe.enable \|\| openFirewall) \|\| passwordFile != null` |
| H7 | **No systemd hardening on the network-facing agent service** — runs as the login user, no `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem`, `UMask` | `modules/nixos/opencode-web/config.nix:118-140` | add the sandbox flags that do not break node/git (`NoNewPrivileges`, `PrivateTmp`, `RestrictSUIDSGID`, `UMask=0077`, `ProtectSystem=strict` + `ReadWritePaths`) |
| H8 | **`merge-per-host.yml` auto-merges to `master` after only `nix build --dry-run`** | `.github/workflows/merge-per-host.yml:28-57` | require the smart-ci run for the SHA (or PR + auto-merge), as `.github/workflows/README.md:46-47` already claims |
| H9 | Predictable `/tmp` paths in eval helpers (`/tmp/opencode/*.err`) and gitreposync's `/tmp/git-sync-err-*` | `tools/app-script.sh:66-68`, `tools/module-eval.sh:138-140`, `modules/nixos/gitreposync/services.nix:21,44,55` | `mktemp` / `$XDG_RUNTIME_DIR` |
| H10 | Commit-helper evidence accepts `../` traversal (`$REPO_ROOT/$path` only existence-checked) | `tools/self-improve-commit.sh:163-174` | `realpath` and require the result to stay under `$REPO_ROOT` |

Verified non-issues: no plaintext secrets in `modules/nixos/secrets/` (26 binary +
10 armored `.age`), `auth.json` is currently `0600`, and `tools/*.sh` otherwise use
`set -euo pipefail` with `mktemp`.

---

## 4. Modularity & drift

### 4.1 `modules/home/opencode` is the repo's largest module

`config.nix` **977 lines** + `options.nix` **1,227 lines** in one pair, versus
`providers.nix` (123), `usage.nix` (157), `fallback.nix` (109). The natural seams:

- `wrapper.nix` + `wrapper.sh` — `config.nix:34-175` is ~100 lines of inline bash
  (stale-service guard, session gate, `--model` injection).
- `permissions.nix` — the V1→V2 conversion (`:258-312`) and external-dir/policy rules
  (`:351-406`).
- `auth.nix` — `:408-472`; this is the only place `{file:…}`/`auth.json` knowledge
  should live.
- `catalog.nix` — the "what this repo ships" registry (`:476-719`: agents, subagents,
  tools, skills, commands, pluginFiles, MCP).
- `models.nix` — per-model limits/effort (`:762-791`).

**A provider is currently declared in four places:** `options.nix:226-452`,
`providers.nix:56-79`, `config.nix:413-435`, and `tests.nix:9-24` **plus** the
zsh+bash export blocks (`tests.nix:~300-345`). Adding one provider is a 4–5 file edit,
and the lists already disagree (DeepInfra is intentional; Azure is gated twice).
`providers.nix` should become the single registry and derive the other three.

### 4.2 Dead / inert surface (delete before splitting)

- `modelFallback.enable` is set (`modules/nixos/homeManager/config.nix:214`) and read by
  nothing (`fallback.nix` gates on `chains != { }`).
- Four fallback chains for agents that no longer exist — `learning-promoter`,
  `scout-skeptical`, `qa-verification`, `adversarial`
  (`modules/nixos/homeManager/config.nix:241-260`); they are serialized into
  `model-fallback.json` and asserted by a test, so they look alive.
- `enableLsp` (`options.nix:911`) is declared, documented in `HEATMAP.md`, and never
  read; `tui` (`options.nix:753`) and `temperature`/`top_p` are V1/inert by their own
  comments.
- `usage.nix:18` defines `usageJson` that nothing uses; the real cache path is
  hardcoded in three other places, so overriding `modelFallback.cacheFile` desyncs the
  writer from the reader.
- `theme.nix` (100 lines) emits the V1 `defs`+`theme` shape that V2 ignores (its own
  comment says so).

### 4.3 Two tool layers, one of them stale

`.opencode/tools/{nix-eval,nix-hosts}.ts` and
`modules/home/opencode/tools/{nix-eval,nix-hosts}.ts` define the **same tool names**
with different implementations (md5 differs; the project copy has no cgroup memory cap
and no V2 tool shape). `docs/tools/README.md` describes both layers but not which wins.
Either delete the project duplicates or rename them; do not leave two `nix-eval`s.

### 4.4 Prompt duplication (the biggest drift generator)

- `skills/git-staging-commit-push.md` (493 lines) ↔ `commands/git-commit-push.md`
  (400) are the same workflow; each carries 130–155 lines of RUN LOG that cite
  **line numbers in the other file** (skill:360 notes the same citation is `:279` on
  `server` and `:284` on `master`). ~285 lines of self-referential duplication.
- `commands/nix-refine.md:63-85,680-766` and `commands/nix-doc-audit.md:40-63,761-827`
  each restate the self-improvement checkpoint that `agents/build.md:140-154` already
  delegates to `skills/self-improvement.md` (~190 duplicated lines), and `nix-refine`
  still prescribes `memory_create_entities` as a persistence channel that the skill
  says is the commit-helper.
- `commands/nix-map.md:9-10` says it persists to the memory MCP;
  `commands/nix-refine.md:13-16` says `nix-map` is read-only and persists nothing.
- `agents/researcher.md` is 329 lines, 157 of them RUN LOG of *domain* findings
  (Modrinth/packwiz/GitHub MCP), not prompt lessons.

### 4.5 Docs/metadata drift

- `modules/home/opencode/meta.nix` omits `modelFallback`, `selfImprove`, `policies`,
  `sessionGate`, `serviceStaleGuard`, says "2 custom agents" for 9, and lists 4 of 8
  tools.
- `AGENT.md` tree omits `fallback.nix`, `usage.nix`, `theme.nix`, `options.md`,
  `key-toggle.sh`, `model-select.*`, `snapshot-roll.sh`; skill tables list 12/9 of 17.
- `tests.nix:225` indexes `cfg.agents.${a}.permission.tools.…` while `permission`
  defaults to `null` — an eval error waiting for the first agent without `permission`.

---

## 5. Speed: eval and CI

### 5.1 The dev loop

- Warm `nix eval --raw …desktop…toplevel.drvPath`: **18.5 s wall** (19.7 s user) —
  better than the 33.6 s measured in the morning audit, still the dominant local cost.
- **507 `nix eval` shell calls in 30 days** in this repo's sessions. Breakdown: 168
  other option/eval, 114 home-manager option, 90 `--expr`, 73 `drvPath`, 60 `--apply`.
  At ~20 s each that is **~2.8 h/month** of pure eval.
- `just module-eval` takes one option per invocation. Extend it with repeatable
  `--option`/`--get` so N option checks share one evaluation (proposal recorded in
  `EFFICIENCY-PROPOSALS.md`).
- Every host imports the same flat 94-entry list (`modules/nixos/common.nix:24-176`):
  `wsl`/`minimal`/`oracle` instantiate hyprland, gnome, houdini, comfyui, steam,
  jellyfin, the *arr stack, game servers, proxy and monitoring graphs. 111 modules ship
  `tests.nix` files (mostly `assertions`), so each host evaluates all of them. Splitting `common.nix` into a
  `core` + opt-in domains is the largest eval win and removes the class of
  `nix flake check` OOM recorded in `GOTCHAS.md` (2026-10-19).
- Three `perSystem` modules re-instantiate every host graph for a package build:
  `modules/flake-parts/packages.nix:18-36`, `test-runner.nix:12-19`,
  `vm/config.nix:31-53` (`extendModules` per host, ~15 fixpoint builds). Push these
  behind host attrs or a flake option.
- No `readFile` of `GOTCHAS.md`/`HEATMAP.md` at eval (good). The opencode prompts/skills
  are ~170 KB read per host (`config.nix:511,524,551-567`) — acceptable.

### 5.2 CI

- **`nix flake check --no-build` passes locally today** (exit 0, "all checks passed"),
  but is disabled in every workflow: `ci.yml:52-57` (commented), `smart-ci.yml:137-152`
  + `:551,563-566` (hand-rolled eval + "non-critical"), `module-lint.yml:72-76`
  (`continue-on-error`). Consequence: `checks.build-<host>` and the Ventoy
  deploy-script tests never run anywhere.
- **No eval job gates on `home-modules`** (`smart-ci.yml:159-262`), and the one
  `eval-home` job (`:267-292`) evaluates `.#homeConfigurations`, which does not exist.
  A broken home module reaches `master` with only a format check.
- Path filters are defeated on push by `|| github.event_name == 'push'`, and
  `autoPush = true` pushes every 5 min — so the full eval/nixtest matrix runs on every
  agent commit.
- The eval matrix is duplicated 6+ times with **different host sets**; `oracle` is in
  none of them. Format is checked by 3 implementations with different exclusions
  (`local-verify.yml` does not exclude `templates/`).
- `merge-per-host.yml` merges to `master` with only `nix build --dry-run`; the workflow
  README claims PR + auto-merge.
- `update-flake.yml:43` uses `nix flake lock --update-input`, removed in Nix 2.19
  (AGENTS §8 already says `nix flake update <input>`).
- None of the 14 workflows sets `timeout-minutes`; 6 set `concurrency`.
- `tools/test-self-improve-commit.sh` (the only regression test for agent tooling) runs
  only via `just check-all`, never in CI. No test covers `session-stats.py`,
  `gotcha.py`, `proposals.sh`, `module-eval.sh`, `git-preflight.sh`,
  `nixtest-filter.py`, or the `self-improve-guard` plugin.

---

## 6. Repo hygiene

- `AllTheTech-tiers-full.json` (**10.5 MB**) and `AllTheTech-mob-tiers-full.json`
  (287 KB) are tracked at the repo root and referenced by nothing. The minecraft
  `AllTheTech` directory already has a home for data
  (`modules/nixos/minecraft-server/modpacks/AllTheTech/`).
- `.git` is 121 MB, dominated by one **84 MB pack** for 894 text `.nix` files — worth
  `git verify-pack` + `filter-repo` if history size matters.
- `desktop.qcow2` (952 MB) and `arch_userspace.tar.gz` (725 MB) sit in the working tree
  (gitignored, not tracked) and slow `find`-based recipes; move them out of the repo.
- `flake.nix:9` carries an all-caps profanity comment about nixpkgs in a **public** repo.
- `packages/opencode-models/__pycache__/` is noise in a shipped package directory.

---

## 7. Recommended plan

Ranked by payoff/effort. "S" < 1 h, "M" half day, "L" multi-session.

| # | Change | Effort | Why |
|---|---|---|---|
| 1 | Scope MCP: preset/profile opt-in, one registry, per-agent tool denies | S–M | ~2.5 GiB RSS + ~173 tool schemas + supply chain removed from most sessions; closes the injection path |
| 2 | Close H1–H7 (tool injection, agenix allow, auth key handling, web auth/sandbox) | S–M | Small diffs, high blast-radius reduction |
| 3 | Add `python3` + `jq` to `modules/home/core/tools.nix` | S | `just lens/gotcha/…` are broken on 4 of 6 hosts today |
| 4 | Gate `merge-per-host` on CI; add `timeout-minutes`/`concurrency`; delete duplicate workflows | S–M | The only unattended path to `master` becomes verified |
| 5 | One `eval-hosts` matrix incl. `oracle`, `drvPath` instead of `--json`, add `home-modules` to the gate, re-enable `nix flake check` | M | Removes ~11 duplicate jobs and two blind spots; un-deads `checks.*` |
| 6 | Split `common.nix` into core + opt-in domains; move `extendModules` out of `perSystem` | M–L | Largest eval win; removes the OOM class |
| 7 | Split `opencode/config.nix` (`wrapper`, `permissions`, `auth`, `catalog`, `models`) and make `providers.nix` the registry; delete the dead options/chains/theme | M | One provider edit, not five; removes ~300 lines of dead config |
| 8 | Extend `module-eval` with repeatable `--option`/`--get` | S | Collapses the 282 option/`--apply` evals/month into one eval each batch |
| 9 | Consolidate the git workflow docs (skill/command) and replace Phase 6 with a pointer | S–M | Removes ~475 duplicated/self-referential lines |
| 10 | CI job for `tools/test-*.sh` + `shellcheck tools/*.sh`; add tests for the guard and the python helpers | M | Load-bearing tooling becomes verifiable |
| 11 | Hygiene: delete/move the two root JSONs and the two VM archives, fix the `flake.nix` comment, update `meta.nix`/`AGENT.md` tables | S | Smaller tree, honest docs |

---

## 8. Repro

```bash
# tool-call mix, last 14 days (all dirs)
DB=~/.local/share/opencode/opencode.db
sqlite3 "$DB" "select json_extract(v.value,'\$.name'), count(*)
  from session_message m, json_each(m.data,'\$.content') v
  where m.type='assistant' and json_extract(v.value,'\$.type')='tool'
    and m.time_created > (strftime('%s','now')-14*86400)*1000
  group by 1 order by 2 desc;"

# nix eval count in this repo, last 30 days
sqlite3 "$DB" "select count(*) from session_message m, json_each(m.data,'\$.content') v
  join session_v2 s on s.id=m.session_id
  where m.type='assistant' and json_extract(v.value,'\$.type')='tool'
    and json_extract(v.value,'\$.name')='shell'
    and s.directory='/home/seanc/nixos-config'
    and m.time_created > (strftime('%s','now')-30*86400)*1000
    and json_extract(v.value,'\$.state.input.command') like '%nix eval%';"

# MCP process + memory footprint
ps -eo rss,cmd | grep -E 'mcp|npm exec' | grep -v grep \
  | awk '{r=rss; n++} END {printf "%d procs, %.2f GiB\n", n, r/1048576}'

# warm eval
time nix eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel.drvPath

# flake check (passes locally on 2026-12-09)
nix flake check --no-build
```
