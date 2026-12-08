# my.llm — colibrì backend + llama-swap gateway.
#
# Design notes (see ./PLAN.md for the full rationale):
#  - The gateway is an UPSTREAM NixOS module (`services.llama-swap`); this file
#    only feeds it, so the unit, config validation and TLS stay upstream's.
#  - Weights are downloaded and imported at activation time by a oneshot unit,
#    never by the Nix store: models range from ~1 GB to hundreds of GB and the
#    store lives on the small root filesystem.
#  - The colibrì package is upstream's, with only `installPhase` replaced. That
#    is deliberate: upstream wraps `coli` with a Python environment that pulls
#    torch, which only its converters need. `coli serve`'s gateway is
#    standard-library-only, so re-wrapping with plain python3 keeps ~2 GB of
#    torch out of the closure (and out of the build).
{ config, lib, pkgs, flake, ... }:
let
  inherit (lib)
    concatStringsSep
    escapeShellArg
    filterAttrs
    mapAttrs'
    mkIf
    nameValuePair
    optional
    optionalAttrs
    ;

  cfg = config.my.llm;
  system = pkgs.stdenv.hostPlatform.system;

  upstreamColibri = flake.inputs.colibri.packages.${system}.default;

  # ── colibrì package ──────────────────────────────────────────────────────
  # Upstream's derivation has no switch for the GPU backends, so `buildPhase`
  # is replaced with the same `make install` plus VK=1/CUDA=1. Vulkan is
  # dlopen'd at runtime (backend_vulkan.c), so the wrapper puts vulkan-loader
  # on LD_LIBRARY_PATH; CUDA is linked by the Makefile with an absolute rpath.
  colibriBackend = cfg.colibri.backend;

  # `coli` is a Python launcher; upstream wraps it with pythonEnv (torch et
  # al). The serve path needs numpy + Pillow (image requests), not torch, so a
  # two-package env keeps the closure small. Generated as a file (not a
  # heredoc) so the Nix string indentation cannot break the shell syntax.
  colibriPython = pkgs.python3.withPackages (ps: [ ps.numpy ps.pillow ]);
  colibriWrapper = pkgs.writeScript "coli" ''
    #!${pkgs.runtimeShell}
    export PYTHONPATH="@out@/lib/colibri"
    ${lib.optionalString (colibriBackend == "vulkan") ''
      export LD_LIBRARY_PATH="${pkgs.vulkan-loader}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      export COLI_VK_SHADERS="@out@/lib/colibri/shaders"
    ''}
    exec ${colibriPython}/bin/python "@out@/lib/colibri/coli" "$@"
  '';

  colibriPkg =
    if cfg.colibri.package != null
    then cfg.colibri.package
    else
      upstreamColibri.overrideAttrs (old: {
        nativeBuildInputs =
          (old.nativeBuildInputs or [ ])
          ++ lib.optionals (colibriBackend == "vulkan") [ pkgs.shaderc pkgs.vulkan-headers ];

        buildPhase = ''
          runHook preBuild
          make -C c install ARCH=x86-64-v3 \
            ${lib.optionalString (colibriBackend == "vulkan") "VK=1"} \
            ${lib.optionalString (colibriBackend == "cuda") "CUDA=1"} \
            DESTDIR=$out PREFIX= BINDIR=/bin LIBEXECDIR=/lib/colibri
          runHook postBuild
        '';

        # Upstream's own install check imports the gateway through `pythonEnv`,
        # which would drag torch back into the closure even with installPhase
        # replaced. Run the same checks against plain python3 instead.
        installCheckPhase = ''
          runHook preInstallCheck
          export PYTHONDONTWRITEBYTECODE=1
          test -x $out/lib/colibri/colibri
          test -x $out/lib/colibri/olmoe
          $out/bin/coli --version
          PYTHONPATH=$out/lib/colibri ${colibriPython}/bin/python -c 'import openai_server, numpy, PIL'
          runHook postInstallCheck
        '';

        installPhase = ''
          runHook preInstall

          # Same fixups as upstream: `make install` misses two files that the
          # packaged Python needs (openai_server imports v4_dsml unconditionally).
          [ -e "$out/lib/colibri/v4_dsml.py" ] || install -m 644 c/v4_dsml.py "$out/lib/colibri/"
          [ -e "$out/lib/colibri/v41_dsml.py" ] || install -m 644 c/v41_dsml.py "$out/lib/colibri/"
          [ -e "$out/lib/colibri/tools/iq3xxs_grid.json" ] || install -m 644 c/tools/iq3xxs_grid.json "$out/lib/colibri/tools/"

          # Vulkan shaders are compiled but `make install` does not stage
          # them; the engine loads them from COLI_VK_SHADERS at run time.
          ${lib.optionalString (colibriBackend == "vulkan") ''
            install -d "$out/lib/colibri/shaders"
            install -m 644 c/shaders/*.spv "$out/lib/colibri/shaders/"
          ''}

          # `coli` dispatches relative to its own directory.
          mv $out/bin/coli $out/lib/colibri/coli
          ln -s ../lib/colibri/colibri $out/bin/colibri

          # Plain-python launcher (see colibriWrapper above). The script is a
          # separate derivation, so `@out@` is the only way to point it at
          # THIS output.
          install -m 755 ${colibriWrapper} $out/bin/coli
          substituteInPlace $out/bin/coli --replace-fail "@out@" "$out"

          runHook postInstall
        '';
      });

  enabledModels = filterAttrs (_: m: m.enable) cfg.models.colibri;

  # ── Ollama registry ──────────────────────────────────────────────────────
  # Placement lives in the declaration (`hosts`), so a model is served here iff
  # this host is listed. Everything else is emitted unchanged.
  hostName = config.networking.hostName;
  ollamaPort = config.my.services.ollama.port;
  registryOllama = filterAttrs (_: m: lib.elem hostName m.hosts) cfg.models.ollama;

  # Ollama's own normalisation (`services.nix` applies the same to the pull
  # tag). Consumers and the gateway both address the model by this id.
  servedId = m: builtins.replaceStrings [ ":" "/" ] [ "-" "-" ] m.tag;

  # The id Ollama itself stores: `ollama create` names a ggufPath model by its
  # normalised tag, while a registry pull keeps the raw tag.
  ollamaModelId = m: if m.ggufPath != null then servedId m else m.tag;

  # Ollama is a PEER, not a model entry: llama-swap requires a `cmd` for every
  # model (an empty one is a start failure), and Ollama owns loading and
  # keep_alive. Peers route without managing a process — Ollama's ids are
  # reachable unqualified too, because it is the only peer.
  ollamaPeer = optionalAttrs (config.my.services.ollama.enable && registryOllama != { }) {
    ollama = {
      proxy = "http://127.0.0.1:${toString ollamaPort}";
      models = map ollamaModelId (lib.attrValues registryOllama);
      # A cold Ollama load answers nothing until the model is resident; the
      # gateway's default response-header timeout is far shorter than that.
      timeouts.responseHeader = cfg.gateway.healthCheckTimeout;
    };
  };

  # Peer models are listed as `ollama/<id>`, but consumers already send the
  # normalised safeName. A profile pin is llama-swap's documented way to give a
  # client a stable name for something else, so each model gets its bare id
  # back as an alias of its peer id.
  ollamaAliases = optionalAttrs (ollamaPeer != { }) {
    llm-ollama = {
      description = "Bare-id aliases for the Ollama peer models";
      pins = lib.listToAttrs (
        map (m: lib.nameValuePair (servedId m) "ollama/${ollamaModelId m}") (lib.attrValues registryOllama)
      );
    };
  };

  # SillyTavern's generated catalog. `contextSize` is derived from `numCtx` and
  # the connection model from the tag, so the old hand-maintained copy (which
  # had to be kept equal by hand — GOTCHAS.md:1694) is gone.
  stModels = filterAttrs (_: m: m.sillyTavern != null) registryOllama;

  # The option exists on every host because common.nix imports the SillyTavern
  # wrapper unconditionally (its default.nix imports the upstream module), so
  # this is assigned unconditionally — a `config ? services` guard here would
  # force `config` while the module fixpoint is still being built.
  sillyTavernCatalog = mapAttrs'
    (name: m: nameValuePair m.sillyTavern.key {
      contextSize = m.numCtx;
      connection = {
        url = "http://127.0.0.1:${toString ollamaPort}/v1";
        model = servedId m;
      };
      inherit (m.sillyTavern) presets;
    })
    stModels;

  stDefaults = lib.filterAttrs (_: m: m.sillyTavern != null && m.sillyTavern.default) stModels;

  colibriGateway = mapAttrs'
    (name: m: nameValuePair m.id {
      name = m.id;
      cmd = serveCmd name m;
      checkEndpoint = "/health";
      ttl = if m.ttl != null then m.ttl else cfg.gateway.defaultTtl;
      env = lib.optional (colibriBackend == "vulkan") "COLI_VULKAN=1" ++ m.env;
      capabilities =
        {
          "in" = m.capabilities.input;
          out = m.capabilities.output;
          tools = m.capabilities.tools;
        }
        // optionalAttrs (m.capabilities.context != null) {
          context = m.capabilities.context;
        };
    })
    enabledModels;

  # ${name}/        downloaded GGUF files (resumable, revision-pinned)
  # ${name}/model/  the directory `coli import` writes
  downloadDir = name: "${cfg.colibri.weightsDir}/colibri/${name}";
  modelDir = name: "${downloadDir name}/model";

  hfUrl = source: file: "https://huggingface.co/${source.repo}/resolve/${source.revision}/${file}";

  serveCmd = name: m: concatStringsSep " " (
    [
      "${colibriPkg}/bin/coli"
      "serve"
      "--host"
      "127.0.0.1"
      "--port"
      "\${PORT}" # llama-swap assigns the port and proxies to it by default
      "--model"
      (modelDir name)
      "--model-id"
      m.id
    ]
    ++ optional (m.ctx != null) "--ctx ${toString m.ctx}"
    ++ m.extraArgs
  );

  prepareScript = name: m: ''
    set -euo pipefail

    root=${escapeShellArg (downloadDir name)}
    model=${escapeShellArg (modelDir name)}
    ${pkgs.coreutils}/bin/mkdir -p "$root"

    fetch() {
      url="$1"
      out="$2"
      if [ -s "$out" ] && [ -e "$out.complete" ]; then
        echo "colibrì/${name}: $(basename "$out") already present"
        return 0
      fi
      # A previous run may have left the final path without the marker: either
      # an interrupted direct download (old layout) or a file copied in by hand.
      # Resume it rather than treating "non-empty" as "complete" — importing a
      # truncated GGUF is exactly the failure this guard exists to prevent.
      if [ -s "$out" ] && [ ! -e "$out.part" ]; then
        ${pkgs.coreutils}/bin/mv -f "$out" "$out.part"
      fi
      echo "colibrì/${name}: fetching $url"
      ${pkgs.curl}/bin/curl --fail --location --retry 5 --retry-delay 2 \
        --continue-at - --output "$out.part" "$url"
      ${pkgs.coreutils}/bin/mv -f "$out.part" "$out"
      ${pkgs.coreutils}/bin/touch "$out.complete"
    }

    fetch ${escapeShellArg (hfUrl m.source m.source.file)} "$root/${m.source.file}"
    ${lib.optionalString (m.source.mmproj != null) ''
      fetch ${escapeShellArg (hfUrl m.source m.source.mmproj)} "$root/${m.source.mmproj}"
    ''}

    # Idempotent import: an existing, non-empty model directory is left alone.
    if [ -d "$model" ] && [ -n "$(${pkgs.coreutils}/bin/ls -A "$model")" ]; then
      echo "colibrì/${name}: model directory already imported"
      exit 0
    fi
    echo "colibrì/${name}: importing $(basename ${escapeShellArg m.source.file})"
    ${colibriPkg}/bin/coli import "$root/${m.source.file}" \
      --out "$model" --mode link
  '';
in
{
  config = lib.mkMerge [
    (
      {
        # Registry → Ollama consumer surface. Emitted regardless of the gateway:
        # `my.services.ollama` merges this into its own model set (legacy entries
        # keep working; a duplicate tag is an assertion error there).
        my.llm.hostModels.ollama = mapAttrs'
          (name: m: nameValuePair m.tag (removeAttrs m [ "tag" "hosts" "sillyTavern" ]))
          registryOllama;

        # SillyTavern's generated catalog (empty when no model declares it).
        services.sillytavern-nixos.modelLayers.catalog = sillyTavernCatalog;

        my.llm.hostDefaults.sillyTavern =
          if stDefaults == { }
          then null
          else
            let m = lib.head (lib.attrValues stDefaults);
            in {
              model = servedId m;
              preset = m.sillyTavern.key;
            };
      }
    )

    (mkIf (cfg.gateway.enable || cfg.colibri.enable) {
      assertions = [ ];

      systemd.tmpfiles.rules = optional cfg.colibri.enable
        "d ${cfg.colibri.weightsDir} 0755 root root -";

      # One oneshot per enabled model: download (resumable) + import.
      systemd.services = lib.mkMerge (
        map
          (name:
            let
              m = enabledModels.${name};
            in
            {
              "my-llm-colibri-${name}" = {
                description = "Fetch and prepare colibrì model ${name}";
                wantedBy = [ "multi-user.target" ];
                # Ordered before the gateway so a first request cannot race the
                # import. Not `requires`: a failed download must not take the
                # gateway down for the models that are already present.
                before = optional cfg.gateway.enable "llama-swap.service";
                path = [ pkgs.coreutils pkgs.bash pkgs.curl ];
                script = prepareScript name m;
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  # /mnt/data is `nofail`: without this a failed mount would let
                  # the download land on the root filesystem instead.
                  RequiresMountsFor = [ cfg.colibri.weightsDir ];
                  # Downloads are the point: no CPU quota, but do not let a stalled
                  # fetch time out mid-file.
                  TimeoutStartSec = "infinity";
                };
              };
            })
          (lib.attrNames enabledModels)
      );

      services.llama-swap = mkIf cfg.gateway.enable {
        enable = true;
        port = cfg.gateway.port;
        listenAddress = cfg.gateway.listenAddress;
        openFirewall = cfg.gateway.openFirewall;
        settings = {
          healthCheckTimeout = cfg.gateway.healthCheckTimeout;
          # Surface load progress in the reasoning channel so a cold start does
          # not look like a hung request.
          sendLoadingState = true;
          globalTTL = 0; # per-model ttl is explicit
          models = colibriGateway;
        }
        // optionalAttrs (ollamaPeer != { }) {
          peers = ollamaPeer;
          profiles = ollamaAliases;
          hooks.on_startup.profile = "llm-ollama";
        };
      };

      # Tailnet exposure: tailscale serve -> Caddy -> gateway, prefix stripped.
      my.services.proxy.upstreams.llm = lib.mkIf cfg.gateway.exposeThroughProxy {
        port = cfg.gateway.port;
        path = cfg.gateway.proxyPath;
        displayName = "LLM gateway";
      };
    })
  ];
}
