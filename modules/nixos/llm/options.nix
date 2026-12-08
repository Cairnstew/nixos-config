# my.llm — declarative local-LLM surface.
#
# Phase 1 (this commit): the colibrì backend plus the llama-swap gateway in
# front of it. The unified registry (`my.llm.models.ollama.*`,
# `my.llm.models.llamaCpp.*`, `my.llm.sources.*`, `my.llm.defaults.*`) is
# planned in ./PLAN.md and is intentionally NOT declared yet: the slice has to
# work end-to-end before the registry grows around it.
{ lib, ... }:
let
  inherit (lib) mkEnableOption mkOption types;

  # Where a model's weights come from. Pinned by Hugging Face commit sha, not
  # by branch: the download is resumable and must stay byte-stable across
  # rebuilds. Weights never enter /nix/store (see PLAN.md §5).
  sourceModule = {
    options = {
      repo = mkOption {
        type = types.str;
        example = "LiquidAI/LFM3-VL-2B-GGUF";
        description = "Hugging Face repository id.";
      };
      revision = mkOption {
        type = types.str;
        example = "1add221a5ea6c047fcf1eaaf2d247939d7cf8849";
        description = "Immutable Hugging Face commit sha (not a branch name).";
      };
      file = mkOption {
        type = types.str;
        example = "LFM3-VL-2B-Q4_K_M.gguf";
        description = "GGUF file inside the repository.";
      };
      mmproj = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "mmproj-LFM3-VL-2B-Q8_0.gguf";
        description = "Multimodal projector GGUF, required for vision models.";
      };
    };
  };

  # Facts a client needs from `GET /v1/models`. Kept separate from the model
  # entry so the future registry can hoist it to `my.llm.sources.<name>`.
  capabilitiesModule = {
    options = {
      input = mkOption {
        type = types.listOf (types.enum [ "text" "image" "audio" "video" ]);
        default = [ "text" ];
      };
      output = mkOption {
        type = types.listOf (types.enum [ "text" "audio" "image" "video" "decisions" ]);
        default = [ "text" ];
      };
      tools = mkOption {
        type = types.bool;
        default = false;
        description = "The model supports native tool calling.";
      };
      context = mkOption {
        type = types.nullOr types.int;
        default = null;
        description = "Context window reported to clients (tokens).";
      };
    };
  };
in
{
  options.my.llm = {
    gateway = {
      enable = mkEnableOption ''
        llama-swap gateway: one OpenAI/Anthropic-compatible endpoint in front of
        every local inference backend, with on-demand start and idle unload.

        Note it speaks OpenAI, Anthropic and llama-server APIs — not Ollama's
        native /api/*. Clients that need the native Ollama wire protocol keep
        talking to `my.services.ollama.port` directly.
      '';

      port = mkOption {
        type = types.port;
        default = 9292;
        description = "Port the gateway listens on.";
      };

      listenAddress = mkOption {
        type = types.str;
        default = "127.0.0.1";
        description = "Address the gateway binds to.";
      };

      openFirewall = mkOption {
        type = types.bool;
        default = false;
        description = "Open `port` in the firewall.";
      };

      exposeThroughProxy = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Publish the gateway on the tailnet through `my.services.proxy`: a
          Caddy `handle_path` at `proxyPath` (prefix stripped, so clients use
          `https://<host>/llm/v1/...`), reachable over the tailnet HTTPS port
          that `tailscale serve` already fronts. Access is gated by tailnet
          ACLs only — the gateway is unauthenticated unless an API key is
          added.
        '';
      };

      proxyPath = mkOption {
        type = types.str;
        default = "/llm/";
        description = "URL prefix used when `exposeThroughProxy` is on.";
      };

      healthCheckTimeout = mkOption {
        type = types.int;
        default = 600;
        description = ''
          Seconds the gateway waits for a model to become ready. colibrì loads
          the engine before serving (tens of seconds for a multi-GB model), and
          the countdown restarts while the upstream reports progress.
        '';
      };

      defaultTtl = mkOption {
        type = types.int;
        default = 900;
        description = ''
          Idle seconds before the gateway unloads a model it started. `0`
          disables automatic unloading.
        '';
      };
    };

    colibri = {
      enable = mkEnableOption "colibrì backend (expert weights streamed from disk)";

      package = mkOption {
        type = types.nullOr types.package;
        default = null;
        description = ''
          Override the colibrì package. Defaults to the `colibri` flake input,
          re-wrapped without its converter-only Python environment (torch).
        '';
      };

      backend = mkOption {
        type = types.enum [ "cpu" "vulkan" "cuda" ];
        default = "cpu";
        description = ''
          Engine build: `vulkan` (any Vulkan 1.2 driver, e.g. Mesa/RADV),
          `cuda` (NVIDIA), or `cpu`. Chosen per host — the package is rebuilt
          with VK=1 / CUDA=1, and Vulkan is dlopen'd so the wrapper carries
          vulkan-loader on LD_LIBRARY_PATH.
        '';
      };

      weightsDir = mkOption {
        type = types.str;
        default = "/var/lib/llm";
        description = ''
          Root for downloaded/prepared weights. Must be on a data disk (the
          module asserts `/mnt/...` once a model is enabled): a single model
          ranges from ~1 GB to several hundred GB, so this never goes into the
          Nix store. The prepare unit is `RequiresMountsFor` this path, so an
          unmounted `/mnt` fails the unit instead of filling `/`.
        '';
      };
    };

    models.colibri = mkOption {
      type = types.attrsOf (types.submodule (
        { name, ... }: {
          options = {
            enable = mkEnableOption "this colibrì model";

            id = mkOption {
              type = types.str;
              default = name;
              description = "Model id served to clients (must be unique).";
            };

            source = mkOption {
              type = types.submodule sourceModule;
              description = "Pinned GGUF download.";
            };

            ctx = mkOption {
              type = types.nullOr types.int;
              default = null;
              description = "Context length (--ctx). null lets the engine size it.";
            };

            ttl = mkOption {
              type = types.nullOr types.int;
              default = null;
              description = "Idle unload seconds; null uses `gateway.defaultTtl`.";
            };

            extraArgs = mkOption {
              type = types.listOf types.str;
              default = [ ];
              description = "Extra arguments appended to `coli serve`.";
            };

            env = mkOption {
              type = types.listOf types.str;
              default = [ ];
              example = [ "COLI_VK_DENSE=0" "COLI_VK_TIER_GB=5" ];
              description = ''
                Extra environment variables for this model's engine process
                (`NAME=value`). Merged after the backend's own variables, so a
                per-model tuning knob cannot drop `COLI_VULKAN=1`. The engine's
                memory policy (tier budget, dense chain, host pool) is only
                reachable through environment variables, not flags.
              '';
            };

            capabilities = mkOption {
              type = types.submodule capabilitiesModule;
              default = { };
              description = "Capabilities advertised on `GET /v1/models`.";
            };
          };
        }
      ));
      default = { };
      description = "colibrì models served through the gateway.";
    };

    models.ollama = mkOption {
      type = types.attrsOf (types.submoduleWith {
        modules = [
          # Same field set as `my.services.ollama.models`, shared so a model
          # moved between the two cannot drift in shape.
          (import ../ollama/model-options.nix { inherit lib; })
          ({ name, ... }: {
            config.name = lib.mkDefault name;
            options = {
              tag = mkOption {
                type = types.str;
                default = name;
                description = ''
                  Ollama tag/id. For a registry pull this is the raw
                  `hf.co/...:QUANT` tag; consumers must use the slash- and
                  colon-normalised safeName (see `servedId` in config.nix).
                '';
              };
              hosts = mkOption {
                type = types.listOf types.str;
                default = [ ];
                example = [ "server" ];
                description = ''
                  Hosts that serve this model. Placement lives in the
                  declaration: an empty list means it is declared but served
                  nowhere.
                '';
              };

              sillyTavern = mkOption {
                type = types.nullOr (types.submodule {
                  options = {
                    key = mkOption {
                      type = types.str;
                      example = "stheno-8b";
                      description = ''
                        SillyTavern catalog/preset key. `contextSize` is
                        derived from `numCtx` and `connection.model` from the
                        tag, so neither is repeated here.
                      '';
                    };
                    presets = mkOption {
                      type = types.attrsOf types.anything;
                      default = { };
                      description = "`modelLayers` presets: openai, reasoning, sysprompt, context, instruct.";
                    };
                    default = mkOption {
                      type = types.bool;
                      default = false;
                      description = ''
                        Use as SillyTavern's default model/preset. At most one
                        model may set it; the host default is derived from it so
                        the id is not repeated in a host config.
                      '';
                    };
                  };
                });
                default = null;
                description = "Expose this model to SillyTavern's generated catalog.";
              };
            };
          })
        ];
      });
      default = { };
      description = ''
        Ollama models in one place. Emitted into `my.services.ollama.models`
        for every host listed in `hosts`, and into the gateway as proxy
        entries. Legacy `my.services.ollama.models` entries still work;
        declaring the same tag in both is an assertion error.
      '';
    };

    # Derived, read-only: what the backend modules consume for THIS host.
    # `internal` keeps it out of the docs; consumers (and tests) read it
    # instead of re-deriving the host filter.
    hostDefaults.sillyTavern = mkOption {
      type = types.nullOr (types.submodule {
        options = {
          model = mkOption { type = types.str; description = "Ollama id to put in the connection profile."; };
          preset = mkOption { type = types.str; description = "Generated preset name / catalog key."; };
        };
      });
      readOnly = true;
      internal = true;
      description = "Computed: the registry model marked `sillyTavern.default` on this host.";
    };

    hostModels.ollama = mkOption {
      type = types.attrsOf (types.submodule (import ../ollama/model-options.nix { inherit lib; }));
      readOnly = true;
      internal = true;
      description = "Computed: registry Ollama models placed on this host.";
    };
  };
}
