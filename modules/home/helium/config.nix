# modules/home/helium/config.nix
{ config, lib, pkgs, ... }:
let
  cfg = config.my.programs.helium;

  bookmarksLib = import ../../nixos/helium/bookmarks.nix { inherit lib; };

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

  # ── One-time profile seed ────────────────────────────────────────────────
  # Helium reads neither user-level policy files nor /etc/chromium/
  # initial_preferences, so the only per-user channel for its own prefs and for
  # editable bookmarks is the profile directory itself. Chromium owns those
  # files once the profile exists, so they are written exactly once, guarded by
  # a non-existence test — never overwritten on a later activation.
  seedPrefs = cfg.initialPrefs != { };
  seedBookmarks = cfg.initialBookmarks != [ ];

  prefsFile = pkgs.writeText "helium-initial-preferences.json" (builtins.toJSON cfg.initialPrefs);
  bookmarksFile = pkgs.writeText "helium-initial-bookmarks.json" (
    builtins.toJSON (bookmarksLib.toProfileJson cfg.initialBookmarks)
  );

  seedScript =
    ''
      profile=${lib.escapeShellArg cfg.profileDir}
    ''
    + lib.optionalString seedPrefs ''
      if [ ! -e "$profile/Default/Preferences" ]; then
        $DRY_RUN_CMD mkdir -p "$profile/Default"
        $DRY_RUN_CMD chmod 0700 "$profile" "$profile/Default"
        $DRY_RUN_CMD cp ${prefsFile} "$profile/Default/Preferences"
        $DRY_RUN_CMD chmod 0600 "$profile/Default/Preferences"
      fi
    ''
    + lib.optionalString seedBookmarks ''
      if [ ! -e "$profile/Default/Bookmarks" ]; then
        $DRY_RUN_CMD mkdir -p "$profile/Default"
        $DRY_RUN_CMD chmod 0700 "$profile" "$profile/Default"
        $DRY_RUN_CMD cp ${bookmarksFile} "$profile/Default/Bookmarks"
        $DRY_RUN_CMD chmod 0600 "$profile/Default/Bookmarks"
      fi
    '';
in
{
  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    # modules/home/user-defaults.nix assigns these keys unconditionally from
    # `flake.config.defaults.browser`, so an opt-in override has to be mkForce'd.
    xdg.mimeApps.defaultApplications =
      lib.mkIf cfg.defaultBrowser (lib.mapAttrs (_: lib.mkForce) browserHandlers);

    home.activation.seedHeliumProfile = lib.mkIf (seedPrefs || seedBookmarks) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] seedScript
    );
  };
}
