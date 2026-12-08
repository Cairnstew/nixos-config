# modules/home/helium/config.nix
{ config, lib, ... }:
let
  cfg = config.my.programs.helium;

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

    # modules/home/user-defaults.nix assigns these keys unconditionally from
    # `flake.config.defaults.browser`, so an opt-in override has to be mkForce'd.
    xdg.mimeApps.defaultApplications =
      lib.mkIf cfg.defaultBrowser (lib.mapAttrs (_: lib.mkForce) browserHandlers);
  };
}
