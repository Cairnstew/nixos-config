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
  #
  # The new-tab options add their prefs to the same seed; the wallpaper file is
  # the exception and is written on every activation (declarative ownership).
  newTabPrefs = lib.recursiveUpdate
    (lib.optionalAttrs (cfg.newTabBackground != null) {
      ntp.custom_background_local_to_device = true;
    })
    (lib.optionalAttrs (cfg.newTabShortcuts != [ ]) {
      custom_links = {
        initialized = true;
        list = map
          (s: {
            isMostVisited = false;
            inherit (s) title url;
          })
          cfg.newTabShortcuts;
      };
      ntp = {
        custom_links_visible = true;
        shortcuts_auto_removal_disabled = true;
      };
    });

  prefs = lib.recursiveUpdate cfg.initialPrefs newTabPrefs;
  seedPrefs = prefs != { };
  seedBookmarks = cfg.initialBookmarks != [ ];
  backgroundSeed = cfg.newTabBackground != null;

  prefsFile = pkgs.writeText "helium-initial-preferences.json" (builtins.toJSON prefs);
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
    ''
    + lib.optionalString backgroundSeed ''
      if [ ! -d "$profile/Default" ]; then
        $DRY_RUN_CMD mkdir -p "$profile/Default"
        $DRY_RUN_CMD chmod 0700 "$profile" "$profile/Default"
      fi
      $DRY_RUN_CMD cp ${cfg.newTabBackground} "$profile/Default/background.jpg"
      $DRY_RUN_CMD chmod 0600 "$profile/Default/background.jpg"
    '';

  # ── Widevine CDM ──────────────────────────────────────────────────────────
  # Chromium only loads a CDM that the per-profile hint file points at, and the
  # hinted directory must live under <profile>/WidevineCdm. Nixpkgs' package
  # already has the component layout (manifest.json + linux_x64/libwidevinecdm.so).
  widevineCdm = "${cfg.widevine.package}/share/google/chrome/WidevineCdm";
  widevineVersion = (builtins.fromJSON (builtins.readFile "${widevineCdm}/manifest.json")).version;
  widevineHint = pkgs.writeText "helium-widevine-hint.json" (
    builtins.toJSON { Path = "${cfg.profileDir}/WidevineCdm/${widevineVersion}"; }
  );

  widevineScript = ''
    cdmRoot=${lib.escapeShellArg "${cfg.profileDir}/WidevineCdm"}
    cdmDir="$cdmRoot/${widevineVersion}"
    $DRY_RUN_CMD mkdir -p "$cdmRoot"
    # Keep a real component-updated CDM if Chromium placed one there; replace
    # only our own symlink (or an absent path).
    if [ -L "$cdmDir" ] || [ ! -e "$cdmDir" ]; then
      $DRY_RUN_CMD ln -sfn ${lib.escapeShellArg widevineCdm} "$cdmDir"
    fi
    $DRY_RUN_CMD cp ${widevineHint} "$cdmRoot/latest-component-updated-widevine-cdm"
    $DRY_RUN_CMD chmod 0644 "$cdmRoot/latest-component-updated-widevine-cdm"
  '';
in
{
  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    # modules/home/user-defaults.nix assigns these keys unconditionally from
    # `flake.config.defaults.browser`, so an opt-in override has to be mkForce'd.
    xdg.mimeApps.defaultApplications =
      lib.mkIf cfg.defaultBrowser (lib.mapAttrs (_: lib.mkForce) browserHandlers);

    home.activation.seedHeliumProfile = lib.mkIf (seedPrefs || seedBookmarks || backgroundSeed) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] seedScript
    );

    # Runs on every activation (idempotent): the CDM path and hint must exist
    # before the next Helium start, and a package bump changes the version.
    home.activation.seedHeliumWidevine = lib.mkIf cfg.widevine.enable (
      lib.hm.dag.entryAfter [ "writeBoundary" ] widevineScript
    );
  };
}
