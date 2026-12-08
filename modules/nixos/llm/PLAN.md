# LLM model registry — plan

Status: **phase 1 implemented** (this directory). Phases 2+ are not started.
This file is the working plan; update it as phases land.

## Decisions (agreed 2026-12-03)

1. **Gateway on both hosts** — llama-swap in front on `server` and `desktop`.
2. **Ids stay stable** — existing Ollama tags/safeNames and SillyTavern preset
   keys are not renamed; canonical names are added alongside.
3. **Placement in the declaration** — a model names its hosts; host configs
   stay empty of model lists.
4. **Small pilot first** — one small model, end-to-end, before the registry.
5. **Legacy accepted** — `my.services.ollama.models` keeps working; declaring
   the same id twice is an assertion error, not a silent override.
6. **colibrì via flake input** — `github:JustVugg/colibri`, consumed for its
   package only.

## Problem being solved

Five independent model catalogs, none of which references another:

| # | Catalog | Evidence |
|---|---|---|
| 1 | `my.services.ollama.models` — 8 tags, server-only | `modules/nixos/ollama/options.nix:37-67`, `configurations/nixos/server/default.nix:726-810` |
| 2 | `modelLayers.catalog` — same weights, different ids, `contextSize` manually kept equal to `numCtx` | `server/default.nix:1137-1329`, contract comment `:1130-1131`, `GOTCHAS.md:1694` |
| 3 | `my.programs.opencode.ollamaModels` | `modules/home/opencode/options.nix:456-477` → `providers.nix:19-48` |
| 4 | aider / cline / Continue copies | `aider/options.nix:26`, `cline/options.nix:13-32`, `vscode/config.nix:27-45` |
| 5 | `flake.config.ollamaModels` — **dead**, no reader | `modules/flake-parts/config.nix:318-322` |

Plus three id spaces joined only by comments (raw HF tag → Ollama `safeName`
`services.nix:126` → ST catalog key → `connection.model`), and a hardcoded id
in `modules/nixos/profiles/system/ai.nix:36`.

Every recorded Ollama bug in `GOTCHAS.md` is a *derived-data* bug: inert
`*_default` flags (`:2036`), `think` emitted though rejected (`:294`), stale
presets (`:1720`), duplicate manifests (`:2052`), stale `connection.url`
(`:2068`). A registry that derives instead of copying removes the class.

## Target architecture

```
my.llm.sources.<name>          # weight facts: { hf { repo; revision; file } | local path; }
my.llm.models.<backend>.<name> # ollama | colibri | llamaCpp — per-backend knobs
my.llm.defaults.<consumer>     # "ollama/<name>" | "colibri/<name>" -> resolved per consumer
my.llm.gateway                 # llama-swap: one port, on-demand load, idle unload
```

Shared entry fields (the part every backend needs):

```nix
{ contextLength; capabilities = { input; output; tools; }; hosts = [ "server" ];
  roles = { opencode = "default" | true; aider; cline; sillyTavern; }; }
```

Backend adapters consume the registry and emit the **existing native** options,
so every current consumer keeps working unchanged:

| Emitted target | Replaces |
|---|---|
| `my.services.ollama.models` | hand-written entries (union with legacy, collision = error) |
| `modelLayers.catalog` | hand-written entries; **`contextSize` derived**, killing the `numCtx` contract |
| `my.programs.{opencode,aider,cline}.ollamaModels` | their mirrored copies |
| `letta` / `open-webui` / `risuai` / `jan` defaults | hardcoded ids and `http://ollama:11434` |
| `services.llama-swap.settings.models` | n/a — new |

### Why per-backend nesting (not a flat `my.llm.models.<name>`)

The stacks take disjoint knobs — Ollama needs a Modelfile parameter set, a tag
and a container-visible weight path; llama.cpp needs `weights.path`, `ngl`,
`chat-template-file`; colibrì needs an engine, a prepared directory and a
context. One weight set may also be served by two backends under different ids.
`my.llm.sources` carries the shared half, so nothing is copied.

### Gateway semantics

| Backend | Gateway entry | Lifecycle |
|---|---|---|
| Ollama | `proxy: http://127.0.0.1:11434` + `useModelName: <tag>` | Ollama's own `keep_alive`; proxy-only entries are legal (`cmd` is not required in the schema) |
| colibrì | `cmd: coli serve … --port ${PORT}`, `checkEndpoint: /health` | `ttl` unload; `checkEndpoint` returns 503 while the engine loads |
| llama.cpp | `cmd: llama-server …` | `ttl` unload (supersedes `router.idleUnloadSeconds`, `server/default.nix:865`) |

Limitation to keep documented: the gateway speaks OpenAI/Anthropic/llama-server,
**not** Ollama's native `/api/*`. Native-protocol clients stay on `:11434`.

## Phases

### Phase 1 — colibrì + gateway (DONE)

- `flake.nix`: `colibri` input (`inputs.nixpkgs.follows = "nixpkgs"`).
- `modules/nixos/llm/`: options/config/tests/meta/README; registered in
  `modules/nixos/common.nix`.
- Package: upstream derivation with `installPhase` replaced → plain `python3`
  wrapper, no torch. CPU engine only.
- Weights: resumable `curl` + `coli import --mode link` oneshot per model,
  ordered before the gateway, never `requires`d by it.
- Gateway: `services.llama-swap` fed from `my.llm.models.colibri.*`.
- Pilot: `LiquidAI/LFM3-VL-2B-GGUF` Q4_K_M (1.1 GB) + `mmproj` Q8_0 on desktop.

Validation: `nix eval` the desktop config; `systemctl start
my-llm-colibri-lfm3-vl-2b`; `curl /v1/models`; a chat completion; `POST
/api/models/unload/lfm3-vl-2b`; confirm RSS returns to baseline.

**Validation log (2026-12-03, desktop, CPU engine):**

- `nix build` of the re-wrapped derivation: 232.7 MiB closure, `coli 2.2.0`;
  derivation inputs confirm the torch `python3-*-env` is gone.
- `coli import` picked up the vision tower automatically:
  `vision tower: …/mmproj-LFM3-VL-2B-Q8_0.gguf`, `mode link`.
- `coli serve` alone: `/health` 200 in 2 s, `/v1/models` reports
  `input_modalities: ["text","image"]`, `context_length: 32768`.
- Through the generated, llama-swap-validated YAML: `/v1/models` lists the
  model `status: unloaded`; a chat request cold-started `coli serve` on port
  5800 and returned `"OK."` with `finish_reason: stop`; `/running` showed
  `state: ready`; `POST /api/models/unload/lfm3-vl-2b` returned `OK` and
  `/running` was empty afterwards.

### Phase 1b — the pilot is replaced by Qwen3-Coder-30B-A3B (2026-12-07)

The pipeline worked; the pilot model did not. LFM3-VL-2B decoded at a usable
~29 tok/s but prefilled at ~100 tok/s, so a 4k-token prompt took 39 s and
OpenCode's ~23k-token system prompt was never usable. It was disabled on
2026-12-04, which left the gateway with an empty model list — the reason the
whole feature looked broken.

Desktop now serves **Qwen3-Coder-30B-A3B** (`unsloth/...-GGUF`,
`UD-Q3_K_XL`, 13.8 GB, Apache-2.0): a 3B-active MoE that prefills roughly an
order of magnitude faster, with native XML tool calls. Weights stay on
`/mnt/data/llm` (the RX 6600 XT has 8 GB, so `--ctx 65536` is the ceiling: the
float16 KV cache alone costs ~5.25 GiB there), and OpenCode's provider points
at `colibri/qwen3-coder-30b-a3b`.

Two fixes landed with it:

- The download now writes `*.part` and renames on success, with a `.complete`
  marker. Before, an interrupted `curl` left a **non-empty** file that the next
  run treated as present and then imported as a truncated GGUF.
- `capabilities.tools = true` on both the model entry and the OpenCode
  provider (the engine renders the checkpoint's own XML tool template).

**Measured on desktop (2026-12-07/08, 5600X / 31 GB / RX 6600 XT 8 GB, weights on
the SATA SSD):** ~20 tok/s decode warm on the CPU, ~27 tok/s on a 4k-token first
pass, and a repeated prefix is instant because the engine caches up to 4 GiB of
prompt by content — which matters for OpenCode's ~23k system prompt.

The GPU is reachable through per-model `env` (see
`my.llm.models.colibri.*.env`), not flags, because upstream's memory policy
lives in environment variables. It was measured on 2026-12-08 and is **not**
enabled: the default Vulkan path reserves ~5 GiB for the dense chain and leaves
the tier 0 bytes, and the split that fits an 8 GB card (trunk on the CPU, chain
off, `COLI_VK_WINDOW_ASK_MB=512`, `COLI_VK_TIER_GB=5`, `COLI_VK_TIER_HOST=0`)
holds only ~2.2k of 6144 experts. Through the gateway that was **6.5 tok/s
decode vs 10.5 on the CPU**, for a 4k prefill of 123 s vs 146 s, and left ~1.2
GB of VRAM. Desktop therefore passes `extraArgs = [ "--gpu" "none" ]`; the
values above are the starting point if a bigger card or a freed desktop makes
the GPU worth retesting.

### Phase 2 — registry skeleton (DONE for Ollama)

`my.llm.models.ollama` + the derived `my.llm.hostModels.ollama` option, the
shared per-model field set (`modules/nixos/ollama/model-options.nix`, extracted
so the legacy and registry surfaces cannot drift), and the 8 models moved into
`modules/nixos/llm/catalog.nix` with `hosts = [ "server" ]`.

Proven lossless on `server`: `my.services.ollama.allModels` and the generated
`ollama-pull-models` script are **byte-identical** to the pre-migration output.
`colibri` models still use `enable` rather than `hosts` — they join this shape
when a second host serves one.

### Phase 3 — Ollama adapter (DONE)

`modules/nixos/ollama/services.nix` reads `cfg.allModels` (= legacy `models`
merged with `my.llm.hostModels.ollama`); the same tag in both surfaces is an
assertion error, not a silent merge. The gateway exposes Ollama as a **peer**
(`peers.ollama`, raw Ollama ids) because llama-swap requires a `cmd` on every
model and an empty one is a start failure — a proxy-only model entry cannot
work. Peer models are addressed as `ollama/<id>`, so a startup profile
(`profiles.llm-ollama`) pins each model's bare safeName to its peer id: clients
keep sending the id they already use. The peer's `responseHeader` timeout is
tied to `healthCheckTimeout` (a cold 7B load takes ~85 s on the 3060, and the
default timeout is far shorter).

Verified on server: bare-id request cold-loaded 4.9 GB into VRAM and generated;
`lumimaid-8b` (ggufPath model, 7.3 GB) routed the same way; a `keep_alive: 0`
call freed the VRAM; `/v1/models` lists 8 peer ids + 7 bare aliases
(`lumimaid-8b` is routable but deduped from the listing because its bare id is
the peer's own model id).

### Phase 3b — colibrì GPU builds (DONE for Vulkan)

`backend = "vulkan"` builds with `VK=1`, installs the 72 `.spv` shaders and
launches with `LD_LIBRARY_PATH` + `COLI_VK_SHADERS`; verified on desktop where
the engine maps `libvulkan` and holds `/dev/dri/renderD128`
(`[VK] ready: AMD Radeon RX 6600 XT (RADV NAVI23)`, dense chain on). `cuda` is
wired (`CUDA=1`) but unbuilt: no host serves colibrì from an NVIDIA card yet.

The original phase note:

`VK=1` (desktop, RADV) / `CUDA=1` (server): override `buildPhase` too, add
`shaderc`/`vulkan-headers` at build and `--prefix LD_LIBRARY_PATH` with the
Vulkan loader (`backend_vulkan.c` dlopens it). Then relax the `gpu = "cpu"`
assertion. Verify on the 6600 (Vulkan) and the 3060 (CUDA).

Sizing caveat for `server` (from the host probe recorded in `GOTCHAS.md`): it
has **15 GiB RAM**, its `/mnt/data` is a **spinning disk**, and `127.0.0.1:8000`
is SillyTavern. So on server the CUDA path is for *VRAM-resident small* models
(a few GB on the 12 GB 3060), not for the 80–500 GB disk-streaming families —
those are desktop/NVMe territory, and the gateway port must stay off 8000.


### Phase 4 — consumers adapter (DONE for SillyTavern)

`my.llm.models.ollama.<tag>.sillyTavern = { key; presets; }` feeds
`services.sillytavern-nixos.modelLayers.catalog`: `contextSize` is derived from
`numCtx`, `connection.url` from the Ollama port, and `connection.model` from
the tag — so the hand-kept "these two numbers must match" contract is gone.
The 8 catalog entries and their presets moved into `catalog.nix` verbatim; the
shared RP sampling baseline is one `rpOpenai` helper (ds-r1 keeps its explicit
preset because its card forbids repetition-penalty samplers).

Proven lossless: server's `modelLayers.catalog` JSON is **byte-identical** to
the pre-migration output (4751 bytes, 8 keys).

Still open in this phase: `my.programs.{opencode,aider,cline}.ollamaModels`,
`vscode.continue.models`, and the letta/open-webui/risuai default ids — they
still carry their own copies. None is set on any host today (`opencode`'s
`ollamaModels` is `{}` everywhere), so wiring them is a no-op until a host
actually configures client-side models.

**OpenCode measured (desktop, 2026-12-04):** the provider is selectable and a
repo run completes (`input: 23440, output: 45`), but prefill on this hybrid
model scales superlinearly — 4.0k tokens = 39 s, 12.3k ≈ 4 min, 23.4k ≈ 20 min
— so it is a smoke test, not an interactive client. Two sizing rules learned:
the model's real limit is 128k (`max_position_embeddings`), and OpenCode
compacts *before* the first request when `context − output − 15 %` is under the
system prompt, which fails on an empty session as `compaction.interrupted`.
The engine also keeps decoding after its client aborts; `ttl = 300` plus
`POST /api/models/unload/<id>` is what releases the card.

**First client wired (desktop):** OpenCode. The gateway is declared as a
`colibri` provider in `configurations/nixos/desktop/default.nix`
(`my.homeManager.extraConfig.my.programs.opencode`), allow-listed through
`policies.extraPolicies` because the repo denies every provider by default and
a narrower config cannot lift a broader deny. `headerTimeout`/`chunkTimeout`
are off and tools are disabled: the 2B pilot needs minutes to prefill
OpenCode's ~12k-token prompt at ~100 tok/s. Verified with
`opencode run --model colibri/lfm3-vl-2b` → `OK`.

### Phase 5 — llama.cpp adapter

Move the six hand-declared `services.llama-cpp-nixos.models` entries
(`server/default.nix:912-1017`) into the registry; keep `ngl`/`flash-attn`/
`repeat-last-n`/`chat-template-file` as backend `args`. Decide whether
llama-swap replaces the upstream router (`idleUnloadSeconds`) or front-ends it.

### Phase 6 — cleanup

Delete `flake.config.ollamaModels` and its 7 populated models (no reader).
Update `HEATMAP.md`, `STRUCTURE.md`, `modules/nixos/llm/README.md`.

### Gateway exposure (DONE)

`my.llm.gateway.exposeThroughProxy` registers an upstream in
`my.services.proxy`: Caddy `handle_path /llm/*` (prefix stripped) in front of
the gateway, reachable at the tailnet HTTPS port that `tailscale serve` already
fronts. Access is tailnet-ACL-gated and the gateway is unauthenticated (no API
key yet) — the same exposure Ollama already has on `0.0.0.0:11434`. Verified on
desktop: `https://desktop.tail685690.ts.net/llm/v1/models` → `lfm3-vl-2b`.

## Coupling that must not break

1. `safeName` = `:`/`/` → `-` (`services.nix:126`); both raw tag and alias exist.
2. `ggufPath` is a **container** path — host bind must match (`options.nix:49-54`).
3. Unit names referenced by hardening quotas; renaming creates units with no
   `ExecStart` (the desktop trap at `desktop/default.nix:100-110`).
4. Container name `ollama` + network alias `ollama` hardcoded by
   open-webui/letta/risuai.
5. ST preset policy `missing` never rewrites; a `connection.url` change needs
   explicit deletion (`GOTCHAS.md:2068`).
6. `opencode_default` / `aider_default` / `cline_default` stay per-module.
7. GPU launch args depend on the host's `gpu.*` profile being enabled.

## Risks

| Risk | Mitigation |
|---|---|
| Upstream `installPhase` drifts on a colibrì bump | pinned rev; README points at `modules/AGENT.md` §4.2 to re-read it; build failure is loud |
| Cold start looks like a hang | `healthCheckTimeout = 600`, `sendLoadingState = true` |
| Download at boot delays the gateway | oneshot is `before`, not `requires`; existing models still serve |
| Model id churn breaks clients | decision 2: ids are added, never renamed |
| Store exhaustion | weights only under `weightsDir`; torch kept out of the closure |
| Disk on desktop `/` is 97 % full | pilot weights go to `weightsDir` override (`/mnt/data`) |

## Deferred / open

- API key for the gateway: needs an `agenix` secret + the
  `config.age.secrets ? "<name>"` guard; not wired (tailnet ACLs only).
- Whether `my.llm.gateway` should replace Ollama as the *default* client target
  on desktop, or stay a secondary endpoint.
- `server` is offline as of 2026-12-04, so its gateway/proxy exposure is
  committed but not deployed.
- CUDA build (`backend = "cuda"`) is wired but never built — needs
  `cudaPackages` + a host that actually serves colibrì from an NVIDIA card.
- `my.llm.models.ollama.*` and `llamaCpp` options are not declared yet by
  design — they land in phases 3 and 5 together with their adapters.
