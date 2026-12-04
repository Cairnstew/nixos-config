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
      # Policy: weights never land on the root filesystem.
      assertion = enabled == { } || lib.hasPrefix "/mnt/" cfg.colibri.weightsDir;
      message = ''
        my.llm.colibri.weightsDir must be under /mnt when a colibrì model is
        enabled: one model is 1-500 GB and / is small.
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
        let
          st = lib.filterAttrs (_: m: m.sillyTavern != null) cfg.models.ollama;
          defaults = lib.filterAttrs (_: m: m.sillyTavern.default) st;
        in
        st == { } || lib.length (lib.attrValues defaults) == 1;
      message = ''
        exactly one my.llm.models.ollama.*.sillyTavern.default must be set:
        SillyTavern's default model/preset is derived from it.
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
