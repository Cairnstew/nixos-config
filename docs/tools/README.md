# Custom Tools — OpenCode and Repo Helpers

This repository has three layers of custom tooling:

| Layer | Location | Loaded by |
|-------|----------|-----------|
| Project-local OpenCode tools | `.opencode/tools/*.ts` | OpenCode when working in this repo |
| Nix-managed OpenCode tools | `modules/home/opencode/tools/*.ts` → `~/.config/opencode/tools/` | The generated `nixos-tools` plugin on every configured host |
| Repo CLI helpers | `tools/*` + `justfile` recipes | You / the agent via `just` |

The sections below describe each layer and how to add to it.

---

## Project-local tools (`.opencode/tools/`)

These have their own `node_modules/` (see `.opencode/package.json`) and may import
`@opencode-ai/plugin`'s `tool()` helper.

| Tool | Description |
|------|-------------|
| `clipboard-write` | Write text to the system clipboard |
| `nix-eval` | Evaluate Nix expressions / flake attributes with GOTCHAS-aware error hints |
| `nix-hosts` | List NixOS/darwin/home hosts with profiles and config paths |
| `nix-lint` | Run `statix` + `deadnix` over the tree |
| `nix-locate` | Query `nix-index` for the package providing a binary |
| `nix-modules` | List modules and their `meta.nix` metadata |
| `nix-options` | Search the `my.*` option registry in `HEATMAP.md` |
| `nix-scaffold` | Generate a package expression with `nix-init` / `nurl` |
| `nom-build` | Build with `nix-output-monitor` for structured output |
| `nvd-diff` | Diff two Nix store paths with `nvd` |

`nix-options` parses the **Option Registry** section of `HEATMAP.md`; it does
not evaluate Nix, so newly added options are only discoverable after they are
added to that registry (or by reading the module's `options.nix`).

---

## Nix-managed tools (`modules/home/opencode/tools/`)

OpenCode 2 no longer auto-loads Home Manager's `~/.config/opencode/tools/`
files. `modules/home/opencode/config.nix` generates a small `nixos-tools`
plugin that imports each rendered tool from
`$XDG_CONFIG_HOME/opencode/tools/` and adapts the V1
`{ description, args, execute }` shape to V2's `ToolInfo`.

| Tool | Description |
|------|-------------|
| `agenix-manager` | Secret status table (requires sudo) |
| `ci-monitor` | Watch/list/view GitHub Actions CI runs |
| `just` | Run `just` recipes (`list`, `run <recipe>`) |
| `nix-eval` | Evaluate Nix with a cgroup memory cap |
| `nix-flake-check` | Run `nix flake check --no-build` |
| `nix-hosts` | List configured hosts, profiles, SSH targets |
| `opencode-models` | Query model pricing/limits/capabilities |
| `tailscale-manager` | Tailscale manager status as JSON (requires sudo) |

These files are plain objects (no `@opencode-ai/plugin` import — the global
tools directory has no `node_modules/`, and the import crashes OpenCode).
`args` is a JSON-Schema-like object, not Zod:

```ts
// modules/home/opencode/tools/my-tool.ts
import { execSync } from "node:child_process";

export default {
  description: "Describe what the tool does for the model",
  args: {
    exampleArg: { type: "string", description: "What this arg is for" },
  },
  async execute(args: { exampleArg?: string }) {
    try {
      return execSync("some-command", { encoding: "utf-8", timeout: 15_000 });
    } catch (e: any) {
      return `command failed:\n${e.stderr || e.message}`;
    }
  },
};
```

Register it in `modules/home/opencode/config.nix` under the `tools` attrset:

```nix
tools = lib.mkDefault {
  my-tool = ./tools/my-tool.ts;
};
```

Then `git add` the new `.ts` file (Nix flakes only see tracked files) and run
`nix run` / `nixos-rebuild switch`. The wrapper detects the changed config and
restarts the stale OpenCode background service on the next invocation.

---

## Repo CLI helpers (`tools/`)

These are not OpenCode tools — they are scripts with `just` wrappers:

| Recipe | Helper |
|--------|--------|
| `just lens` | `tools/session-stats.py` |
| `just proposals` | `tools/proposals.sh` |
| `just resolve-log-conflict` | `tools/resolve-log-conflict.py` |
| `just disk-audit` | `tools/disk-audit.sh` |
| `just theme-probe` | `tools/theme-probe.nix` |
| `just git-preflight` | `tools/git-preflight.sh` |
| `just app-script` | `tools/app-script.sh` |
| `just module-eval` | `tools/module-eval.sh` |
| `just verify-live` | `tools/verify-live.sh` |
| `just wayland-state` | `tools/wayland-state.sh` |
| `just gotcha` | `tools/gotcha.py` |
| `just db-maintenance` | `tools/opencode-db-maintenance.sh` |
| `just nixtest-only` / `just nixtest-list` | `tools/nixtest-filter.py` |

`tools/self-improve-commit.sh` is the guarded commit helper for
`Self-Improve:` commits; `tools/test-self-improve-commit.sh` regression-tests
it. See `STRUCTURE.md` for the full file list and `just --list` for recipes.

---

## See Also

- `STRUCTURE.md` — annotated repo layout, including `.opencode/` and `tools/`
- `modules/home/opencode/README.md` — OpenCode module overview
- `modules/home/opencode/AGENT.md` — agent policy for the OpenCode module
- `HEATMAP.md` — task heatmap and the `my.*` option registry
- `GOTCHAS.md` — known footguns (including the `import { tool }` trap)
