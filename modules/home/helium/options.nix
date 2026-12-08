# modules/home/helium/options.nix
# User-level option surface for the Helium browser (Chromium, ungoogled-based).
#
# The package comes from the pinned `helium` flake input, not from this repo:
# that flake repackages imputnet's prebuilt .deb and its CI bumps version +
# source hash daily. Our pin is refreshed by `nix run .#update` and the weekly
# update-flake workflow (it is listed in primary-inputs), so no version or hash
# is ever maintained here.
#
# Policies, extensions and search/homepage defaults live in the NixOS module
# (modules/nixos/helium) — Helium only reads /etc/chromium/policies.
{ flake, lib, pkgs, ... }:
let
  inherit (lib) literalExpression mkOption types;
  system = pkgs.stdenv.hostPlatform.system;
in
{
  options.my.programs.helium = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = "Install the Helium browser (Chromium-based, no Google services).";
    };

    package = mkOption {
      type = types.package;
      default = flake.inputs.helium.packages.${system}.helium;
      defaultText = literalExpression "flake.inputs.helium.packages.\${system}.helium";
      description = ''
        The Helium package to use. Defaults to the prebuilt binary from the
        pinned `helium` flake input. It must expose `override { flags = …; }`
        when `my.programs.helium.flags` is non-empty.
      '';
    };

    flags = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = literalExpression ''[ "--password-store=gnome-libsecret" ]'';
      description = ''
        Command-line flags baked into the browser wrapper (always applied).
        Prefer this over `~/.config/helium-flags.conf`, which is not managed by
        Nix.

        Useful values: `--password-store=gnome-libsecret` (encrypt cookies with
        the desktop keyring; needs `services.gnome.gnome-keyring`),
        `--enable-features=TouchpadOverscrollHistoryNavigation`.
      '';
    };

    defaultBrowser = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Register Helium as the handler for `http(s)`/HTML. This takes priority
        over `my.system.userDefaults` (which derives the browser from
        `flake.config.defaults.browser`) via `mkForce`, so it is explicit opt-in.
      '';
    };
  };
}
