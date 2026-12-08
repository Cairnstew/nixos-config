# modules/home/helium/options.nix
# Option surface for the Helium browser (Chromium, ungoogled-based).
#
# The package comes from the pinned `helium` flake input, not from this repo:
# that flake repackages imputnet's prebuilt .deb and its CI bumps version +
# source hash daily. Our pin is refreshed by `nix run .#update` and the weekly
# update-flake workflow (it is listed in primary-inputs), so no version or hash
# is ever maintained here.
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
      example = literalExpression ''[ "--enable-features=TouchpadOverscrollHistoryNavigation" ]'';
      description = ''
        Command-line flags baked into the browser wrapper (always applied).
        Prefer this over `~/.config/helium-browser-flags.conf`, which is not
        managed by Nix.
      '';
    };

    policies = mkOption {
      type = types.attrs;
      default = { };
      example = literalExpression ''{ PasswordManagerEnabled = false; }'';
      description = ''
        Chrome Enterprise policies, written to
        `~/.config/helium/policies/managed/nixos.json`.
        Policy list: <https://chromeenterprise.google/policies/>.
      '';
    };

    extensions = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = literalExpression ''[ "aeblfdkhhhdcdjpifhhbdiojplfjncoa" ]'';
      description = ''
        Chrome Web Store extension IDs to force-install through the
        `ExtensionSettings` policy (e.g. the 1Password extension
        `aeblfdkhhhdcdjpifhhbdiojplfjncoa`). Merged with any
        `ExtensionSettings` supplied via `my.programs.helium.policies`.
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
