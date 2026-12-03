{ config, lib, pkgs, ... }:
{
  options.my.services.ollama = {
    enable = lib.mkEnableOption "Ollama OCI container service";

    image = lib.mkOption {
      type = lib.types.str;
      default = "ollama/ollama:latest";
      description = "Docker image to use for the Ollama container.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/ollama";
      description = "Host path to persist Ollama model data.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 11434;
      description = "Host port to expose the Ollama API on.";
    };

    host = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0";
      example = "127.0.0.1";
      description = "IP address Ollama listens on inside the container (sets OLLAMA_HOST). Use 0.0.0.0 for Docker port mapping to work.";
    };

    backend = lib.mkOption {
      type = lib.types.enum [ "docker" "podman" ];
      default = "docker";
      description = "OCI container backend to use.";
    };

    models = lib.mkOption {
      # Shared with the `my.llm.models.ollama` registry: see ./model-options.nix.
      type = lib.types.attrsOf (lib.types.submodule (import ./model-options.nix { inherit lib; }));
      default = { };
      description = "Attrset of models to pull and configure after the container starts.";
    };

    allModels = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule (import ./model-options.nix { inherit lib; }));
      readOnly = true;
      internal = true;
      description = "Computed: `models` merged with `my.llm.hostModels.ollama`. Units read this, never `models`.";
    };

    gpu = {
      enable = lib.mkEnableOption "GPU passthrough for the Ollama container";
      type = lib.mkOption { type = lib.types.enum [ "nvidia" "amd" "intel" ]; default = "nvidia"; };
      nvidiaDeviceArg = lib.mkOption { type = lib.types.str; default = "all"; };
      healthCheck = lib.mkOption { type = lib.types.bool; default = true; };
    };

    network = {
      name = lib.mkOption { type = lib.types.str; default = "ollama-net"; };
      alias = lib.mkOption { type = lib.types.str; default = "ollama"; };
    };

    extraVolumes = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; };
    extraOptions = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; };
    environmentVariables = lib.mkOption { type = lib.types.attrsOf lib.types.str; default = { }; };
    logDriver = lib.mkOption { type = lib.types.str; default = "journald"; };
    autoPrune = lib.mkOption { type = lib.types.bool; default = true; };

    restart = {
      policy = lib.mkOption { type = lib.types.str; default = "always"; };
      maxDelaySec = lib.mkOption { type = lib.types.str; default = "1m"; };
      delaySec = lib.mkOption { type = lib.types.str; default = "100ms"; };
      steps = lib.mkOption { type = lib.types.int; default = 9; };
    };

    performance = {
      numParallel = lib.mkOption { type = lib.types.nullOr lib.types.int; default = 1; };
      maxLoadedModels = lib.mkOption { type = lib.types.nullOr lib.types.int; default = 1; };
      maxVram = lib.mkOption { type = lib.types.nullOr lib.types.int; default = null; };
      flashAttention = lib.mkOption { type = lib.types.bool; default = false; };
      # Ollama KV-cache element type. "q8_0" roughly halves KV memory versus
      # f16, which is what lets a larger context fit on a 12 GB card.
      kvCacheType = lib.mkOption {
        type = lib.types.enum [ "" "f16" "q8_0" "q4_0" ];
        default = "";
        description = "OLLAMA_KV_CACHE_TYPE; empty leaves Ollama's default (f16).";
      };
    };

    pull = {
      retries = lib.mkOption {
        type = lib.types.int;
        default = 5;
        description = "Number of times to retry a model pull before failing.";
      };
      retryDelaySec = lib.mkOption {
        type = lib.types.int;
        default = 10;
        description = "Initial delay between pull retries (grows linearly: N * retryDelaySec).";
      };
      restartOnFailure = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "systemd Restart=on-failure for ollama-pull-models: auto-retries a failed pull (with 30s RestartSec) until it succeeds. Disable to fail fast.";
      };
    };

    mcp = {
      enable = lib.mkEnableOption "Ollama MCP server for Cline (supergateway + ollama-mcp-server)";
      port = lib.mkOption { type = lib.types.port; default = 3100; };
      openFirewall = lib.mkOption { type = lib.types.bool; default = false; };
      logLevel = lib.mkOption { type = lib.types.enum [ "debug" "info" "none" ]; default = "info"; };
    };

    tests = {
      enable = lib.mkEnableOption "Ollama smoke-test suite (ollama-smoke-test oneshot + ollama-test CLI)";
      generateModel = lib.mkOption {
        type = lib.types.str;
        default = "";
        description = "Model tag to use for the generate roundtrip in the smoke test.";
      };
    };
  };
}
