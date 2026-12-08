# LLM (colibrì + gateway)

Declarative local-LLM surface. Phase 1 of the unified model registry described
in [PLAN.md](./PLAN.md): the **colibrì backend** and the **llama-swap gateway**,
which gives every local model one endpoint and starts/stops engines on demand.

## Why a gateway

`coli serve` is one model per process with no unload endpoint, and Ollama and
llama.cpp each expose their own port. llama-swap sits in front and routes by
model id: a request for a stopped model starts it, and an idle model is
unloaded after `ttl`. That is the Ollama-like UX — one base URL, pick the model
per request — across heterogeneous engines.

It speaks **OpenAI, Anthropic and llama-server** APIs. It does **not** speak
Ollama's native `/api/*`; clients that need that wire protocol keep talking to
`my.services.ollama.port` directly.

## Options

| Option | Default | Description |
|---|---|---|
| `my.llm.gateway.enable` | `false` | llama-swap in front of the backends |
| `my.llm.gateway.port` | `9292` | Gateway port |
| `my.llm.gateway.listenAddress` | `"127.0.0.1"` | Bind address |
| `my.llm.gateway.defaultTtl` | `900` | Idle seconds before unload (`0` = never) |
| `my.llm.gateway.healthCheckTimeout` | `600` | Cold-start budget |
| `my.llm.gateway.exposeThroughProxy` | `false` | Publish on the tailnet at `https://<host>/llm/v1` via Caddy + tailscale serve |
| `my.llm.gateway.proxyPath` | `"/llm/"` | Prefix used when exposed |
| `my.llm.colibri.enable` | `false` | colibrì backend |
| `my.llm.colibri.weightsDir` | `"/var/lib/llm"` | Weight root (must be under `/mnt` once a model is enabled) |
| `my.llm.colibri.backend` | `"cpu"` | `vulkan` / `cuda` engine build |
| `my.llm.colibri.package` | flake input | Override the engine package |
| `my.llm.models.colibri.<name>.enable` | `false` | Serve this model |
| `my.llm.models.colibri.<name>.source` | — | `{ repo; revision; file; mmproj; }`, revision pinned to a commit |
| `my.llm.models.colibri.<name>.ctx` | `null` | Context length |
| `my.llm.models.colibri.<name>.ttl` | `null` | Per-model idle unload |
| `my.llm.models.colibri.<name>.env` | `[]` | Extra `NAME=value` env for the engine (memory policy knobs live here) |
| `my.llm.models.colibri.<name>.capabilities` | `{}` | Advertised on `GET /v1/models` |

## SillyTavern

Set `sillyTavern = { key; presets; }` on a model and it is generated into
`services.sillytavern-nixos.modelLayers.catalog`: `contextSize` comes from
`numCtx`, `connection.model` from the tag, `connection.url` from the Ollama
port. Preset files keep upstream's `missing` policy, so an existing preset is
never rewritten — delete it in the UI if a `connection.*` value changes.

## OpenCode

Desktop declares the gateway as a `colibri` provider, so the models show up in
`/models` and `opencode models` as `colibri/<id>`:

```nix
my.programs.opencode = {
  # The repo denies every provider by default; this appends after that list.
  policies.extraPolicies = [
    { action = "provider.use"; effect = "allow"; resource = "colibri"; }
  ];
  settings.providers.colibri = {
    package = "@opencode/ai/providers/openai-compatible";
    settings = {
      baseURL = "http://127.0.0.1:9292/v1";
      apiKey = "local";            # the gateway is unauthenticated
      headerTimeout = false;       # a cold start + prefill exceeds 5 minutes
      chunkTimeout = false;
    };
    models."qwen3-coder-30b-a3b" = {
      capabilities.tools = true;
      limit = { context = 65536; output = 8192; };
    };
  };
};
```

A project `opencode.json` cannot whitelist it: OpenCode never lets a narrower
config lift a broader provider deny.

Size the prompt before blaming the model. The window has to cover the whole
system prompt: this repo sends **23,440 tokens** (12,300 with no `AGENTS.md`),
and OpenCode needs `context − output − 15 %` free or it compacts *before* the
first request — which fails on an empty session as `compaction.interrupted`.

The current model is **Qwen3-Coder-30B-A3B** (`UD-Q3_K_XL`, 13.8 GB): 48
attention layers, 128 experts top-8, 3B active, no thinking, Apache-2.0. It
replaced the LFM3-VL-2B pilot on 2026-12-07 — the 2B decoded fine (~29 tok/s)
but prefilled at ~100 tok/s, so 4k tokens took 39 s and a 23k-token prompt
never became usable. A 3B-active MoE prefills roughly an order of magnitude
faster, which is what makes the gateway viable inside OpenCode.

Use `opencode run --standalone` for a client test — a plain `opencode run`
restarts the shared service when the config changed and aborts whatever the
session was doing. Cancel a stuck generation with
`curl -X POST http://127.0.0.1:9292/api/models/unload/<id>`; the engine keeps
decoding after its client disconnects and only unload stops it.

## Usage
```nix
my.llm = {
  gateway.enable = true;

  colibri = {
    enable = true;
    weightsDir = "/mnt/data/llm";
  };

  models.colibri."qwen3-coder-30b-a3b" = {
    enable = true;
    source = {
      repo = "unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF";
      revision = "b17cb02dd882d5b6ab62fc777ad2995f19668350";
      file = "Qwen3-Coder-30B-A3B-Instruct-UD-Q3_K_XL.gguf";
    };
    ctx = 65536;
    capabilities = { tools = true; context = 65536; };
  };
};
```

Then:

```sh
curl -s http://127.0.0.1:9292/v1/models | jq '.data[].id'
curl -s http://127.0.0.1:9292/v1/chat/completions \
  -H 'content-type: application/json' \
  -d '{"model":"qwen3-coder-30b-a3b","messages":[{"role":"user","content":"hi"}]}'

curl -X POST http://127.0.0.1:9292/api/models/unload/qwen3-coder-30b-a3b   # force unload
curl -s http://127.0.0.1:9292/running                                      # what is loaded
```

## Gateway ids

| Backend | Listed id | What to send |
|---|---|---|
| colibrì | `<id>` (e.g. `qwen3-coder-30b-a3b`) | the listed id; the gateway starts/stops the engine |
| Ollama | `ollama/<ollama id>` and the bare safeName | the bare safeName (`hf.co-Lewdiculous-…`) — same id consumers already use |

Ollama is wired as a llama-swap **peer**, not as model entries: every model
entry requires a `cmd`, and Ollama is already running under systemd. Peers are
addressed as `peer/id`, so `profiles.llm-ollama` (activated on startup) pins
each bare safeName to its peer id. One consequence worth knowing: `lumimaid-8b`
is routable by its bare id but not *listed* — its bare id equals the peer's own
model id, so llama-swap dedupes it from the list.

Cold starts are slow by design: a 7B model takes ~85 s to load on the server's
3060 and the peer's `responseHeader` timeout is tied to
`my.llm.gateway.healthCheckTimeout` (default 600 s) so a cold request waits
instead of failing.

## How weights are handled

`systemd.services.my-llm-colibri-<name>` is a oneshot that (1) downloads the
pinned GGUF files with `curl --continue-at -` into
`<weightsDir>/colibri/<name>/`, and (2) runs `coli import --mode link` into
`<weightsDir>/colibri/<name>/model/` once. Both steps are idempotent, so a
rebuild or a reboot resumes rather than restarts. Nothing is fetched into the
Nix store.

The unit is ordered `before` the gateway but is **not** `requires`d by it — a
failed download must not take down models that are already present.

## Packaging note

The `colibri` flake input is consumed for its package only. `installPhase` is
replaced so `coli` is wrapped with plain `python3`: upstream's `pythonEnv`
pulls torch for its *converters*, which `coli serve` never imports (~2 GB kept
out of every host's closure). Because of this, bumping the `colibri` input
warrants re-reading its `flake.nix` `installPhase` — see `modules/AGENT.md` §4.2
(`upstream.mode = "wrapped"`).

## Tests

`tests.nix` asserts: a model cannot be enabled without `colibri.enable`; ids are
unique; `source.revision` is pinned; `weightsDir` is absolute and under `/mnt`
once a model is enabled; the gateway port does not collide with Ollama's.
