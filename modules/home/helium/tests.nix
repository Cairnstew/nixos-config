# modules/home/helium/tests.nix
# L0 assertions. Helium is a user-scoped browser (no systemd unit, no port), so
# L1/L2 do not apply.
{ config, lib, ... }:
let
  cfg = config.my.programs.helium;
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
    ];
  };
}
