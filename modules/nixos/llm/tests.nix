{ config, lib, ... }:
let
  cfg = config.my.llm;
  enabled = lib.filterAttrs (_: m: m.enable) cfg.models.colibri;
  models = lib.attrValues enabled;
  ids = map (m: m.id) models;
in
{
  assertions = [
    {
      assertion = enabled == { } || cfg.colibri.enable;
      message = ''
        my.llm.models.colibri.*.enable requires my.llm.colibri.enable = true.
      '';
    }
    {
      assertion = lib.length ids == lib.length (lib.unique ids);
      message = ''
        my.llm.models.colibri.*.id must be unique: two enabled models would
        claim the same id on the gateway.
      '';
    }
    {
      assertion = lib.all (m: m.source.revision != "") models;
      message = ''
        my.llm.models.colibri.*.source.revision must be a pinned commit sha,
        not a branch: the download is resumable and must stay byte-stable.
      '';
    }
    {
      assertion = lib.hasPrefix "/" cfg.colibri.weightsDir;
      message = "my.llm.colibri.weightsDir must be an absolute path.";
    }
    {
      # Phase 1 only builds the CPU engine. A GPU request would silently run on
      # the CPU, which is worse than failing: say so instead.
      assertion = lib.all (m: m.gpu == "cpu") models;
      message = ''
        my.llm.models.colibri.*.gpu: only "cpu" is wired in this phase.
        GPU builds (VK=1 / CUDA=1, plus a Vulkan loader on the wrapper rpath)
        are phase 3b in modules/nixos/llm/PLAN.md.
      '';
    }
    {
      assertion = !cfg.gateway.enable || cfg.gateway.port != config.my.services.ollama.port;
      message = ''
        my.llm.gateway.port must differ from my.services.ollama.port: the
        gateway fronts the backends and cannot share a port with one.
      '';
    }
    {
      assertion =
        lib.all (m: m.sillyTavern == null || m.numCtx != null) (lib.attrValues cfg.models.ollama);
      message = ''
        my.llm.models.ollama.*.sillyTavern requires numCtx: SillyTavern's
        catalog `contextSize` is derived from it, never hand-written.
      '';
    }
    {
      assertion =
        let keys = map (m: m.sillyTavern.key) (lib.filter (m: m.sillyTavern != null) (lib.attrValues cfg.models.ollama));
        in lib.length keys == lib.length (lib.unique keys);
      message = ''
        my.llm.models.ollama.*.sillyTavern.key must be unique: two models
        would claim the same SillyTavern catalog entry.
      '';
    }
  ];
}
