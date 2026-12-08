# modules/home/helium/config.nix
{ config, lib, ... }:
let
  cfg = config.my.programs.helium;

  # Chrome Enterprise `ExtensionSettings` entries for force-installed Web Store
  # add-ons. Helium has no preinstalled extension policy of its own, so this is
  # how a browser extension becomes declarative and non-removable.
  forceInstalled = lib.genAttrs cfg.extensions (_: {
    installation_mode = "force_installed";
    update_url = "https://clients2.google.com/service/update2/crx";
  });

  policies = cfg.policies // lib.optionalAttrs (cfg.extensions != [ ]) {
    ExtensionSettings = (cfg.policies.ExtensionSettings or { }) // forceInstalled;
  };

  # Flags live inside the derivation's wrapper, so they need `override` rather
  # than a config file. A custom package without the argument is caught by an
  # assertion in tests.nix.
  package =
    if cfg.flags == [ ] then cfg.package else cfg.package.override { flags = cfg.flags; };

  browserHandlers = {
    "text/html" = "helium.desktop";
    "x-scheme-handler/http" = "helium.desktop";
    "x-scheme-handler/https" = "helium.desktop";
    "x-scheme-handler/about" = "helium.desktop";
    "x-scheme-handler/unknown" = "helium.desktop";
  };
in
{
  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    xdg.configFile."helium/policies/managed/nixos.json" =
      lib.mkIf (policies != { }) { text = builtins.toJSON policies; };

    # modules/home/user-defaults.nix assigns these keys unconditionally from
    # `flake.config.defaults.browser`, so an opt-in override has to be mkForce'd.
    xdg.mimeApps.defaultApplications =
      lib.mkIf cfg.defaultBrowser (lib.mapAttrs (_: lib.mkForce) browserHandlers);
  };
}
