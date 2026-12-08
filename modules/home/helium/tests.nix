# modules/home/helium/tests.nix
# L0 assertions. Helium is a user-scoped browser (no systemd unit, no port), so
# L1/L2 do not apply.
{ config, lib, ... }:
let
  cfg = config.my.programs.helium;
  policyFile = "helium/policies/managed/nixos.json";
  policyJson = (config.xdg.configFile.${policyFile} or { }).text or "";
in
{
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.flags == [ ] || cfg.package ? override;
        message = "my.programs.helium.flags requires a package exposing `.override { flags = …; }` (the default Helium derivation does).";
      }
      {
        assertion = lib.getName cfg.package == "helium";
        message = "my.programs.helium.package must be a Helium derivation (pname 'helium').";
      }
      {
        assertion =
          cfg.extensions == [ ]
          || lib.all
            (id: builtins.hasAttr id (builtins.fromJSON policyJson).ExtensionSettings)
            cfg.extensions;
        message = "my.programs.helium.extensions: the generated policy file is missing an ExtensionSettings entry — policies and extensions did not merge.";
      }
    ];
  };
}
