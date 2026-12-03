{ config, lib, ... }:
let
  cfg = config.my.services.ollama;

  # Models placed on this host by the `my.llm` registry (empty when that
  # module is not imported). The legacy surface and the registry may not name
  # the same tag: that would be two sources of truth, not a merge.
  registry =
    if (config ? my.llm) && (config.my.llm ? hostModels)
    then config.my.llm.hostModels.ollama
    else { };
in
{
  assertions = [
    {
      assertion = !cfg.enable || cfg.dataDir != "";
      message = "my.services.ollama.dataDir must not be empty.";
    }
    {
      assertion = !cfg.enable || cfg.port > 0;
      message = "my.services.ollama.port must be a valid port number.";
    }
    {
      assertion = !cfg.enable || lib.intersectLists (lib.attrNames cfg.models) (lib.attrNames registry) == [ ];
      message = ''
        my.services.ollama.models and my.llm.models.ollama declare the same
        model tag. Keep each model in exactly one place: the registry
        (`my.llm.models.ollama.<tag>`) or the legacy host-local
        `my.services.ollama.models.<tag>`.
      '';
    }
  ];
}
