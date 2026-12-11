# Helium theming — the new-tab wallpaper generated from the shared palette.
#
# Helium's UI chrome is not palette-driven, but the new-tab page *is*: Chromium
# renders `<profile>/Default/background.jpg` behind it. The module therefore
# generates a solid PNG in the palette's `background` role and writes it on
# every activation, so the wallpaper follows `my.theming.scheme` (and this
# app's `theme.overrides`) instead of being a checked-in image. The new-tab
# page paints its own opaque theme colour behind the image, so a themed solid
# colour is the only way to keep the page consistent with the scheme.
{ config, lib, pkgs, ... }:

let
  cfg = config.my.programs.helium;

  themeLib = import ../../../lib/theme.nix { inherit lib; };

  # Helium content-sniffs the file, so the `.jpg` name it uses is irrelevant.
  # `pkgs.python3` writes the PNG (stdlib zlib/struct) — Nix has no encoder.
  mkWallpaper =
    color:
    pkgs.runCommand "helium-new-tab-background.png" { } ''
      ${pkgs.python3}/bin/python3 ${./assets/solid-png.py} ${lib.escapeShellArg color} "$out"
    '';
in
{
  # Declared here, not in options.nix: this is Helium's only theming surface.
  options.my.programs.helium.theme = themeLib.mkAppTheme {
    base = config.my.theming.colors;
    extraOptions =
      { config, ... }:
      {
        backgroundImage = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          internal = true;
          default = mkWallpaper config.palette.background;
          defaultText = lib.literalExpression ''
            a 2x2 PNG filled with `theme.palette.background`
          '';
          description = ''
            Derived PNG for the new-tab wallpaper: a solid 2x2 image in the
            resolved `background` role. Read-only; `config.nix` copies it to
            `Default/background.jpg` on activation.
          '';
        };
      };
  };

  config = lib.mkIf (cfg.enable && cfg.theme.enable) {
    # Written on every activation (idempotent): Nix owns the wallpaper, so a
    # Customize Chrome change is reverted on the next switch.
    home.activation.seedHeliumBackground =
      lib.hm.dag.entryAfter [ "writeBoundary" ]
        ''
          profile=${lib.escapeShellArg cfg.profileDir}
          if [ ! -d "$profile/Default" ]; then
            $DRY_RUN_CMD mkdir -p "$profile/Default"
            $DRY_RUN_CMD chmod 0700 "$profile" "$profile/Default"
          fi
          $DRY_RUN_CMD cp ${cfg.theme.backgroundImage} "$profile/Default/background.jpg"
          $DRY_RUN_CMD chmod 0600 "$profile/Default/background.jpg"
        '';
  };
}
