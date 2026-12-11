# modules/home/helium/config.nix
{ config, lib, pkgs, ... }:
let
  cfg = config.my.programs.helium;

  bookmarksLib = import ../../nixos/helium/bookmarks.nix { inherit lib; };

  # Flags live inside the derivation's wrapper, so they need `override` rather
  # than a config file. A custom package without the argument is caught by an
  # assertion in tests.nix.
  package =
    if cfg.runtimeFlags == [ ] then
      cfg.package
    else
      cfg.package.override { flags = cfg.runtimeFlags; };

  # MCP bridge: resolve the CDP port (fixed, or the ephemeral one Chromium
  # writes to DevToolsActivePort) and hand it to chrome-devtools-mcp. The
  # version is pinned deliberately; bump it with the tool's changelog.
  cdpMcp =
    pkgs.writeShellApplication {
      name = "helium-cdp-mcp";
      runtimeInputs = [ pkgs.nodejs pkgs.coreutils ];
      text = ''
        profile=${lib.escapeShellArg cfg.profileDir}
        port=${toString cfg.remoteDebugging.port}
        if [ "$port" = "0" ]; then
          port=""
          for _ in $(seq 1 100); do
            if [ -r "$profile/DevToolsActivePort" ]; then
              IFS= read -r port < "$profile/DevToolsActivePort"
              break
            fi
            sleep 0.2
          done
          if [ -z "$port" ]; then
            echo "helium-cdp-mcp: no DevToolsActivePort under $profile" >&2
            echo "helium-cdp-mcp: start Helium with my.programs.helium.remoteDebugging.enable" >&2
            exit 1
          fi
        fi
        exec npx -y chrome-devtools-mcp@1.16.0 \
          --browserUrl "http://127.0.0.1:$port" \
          --no-usage-statistics --no-performance-crux "$@"
      '';
    };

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
  # The themed new-tab wallpaper is the exception: `theme.nix` writes it on
  # every activation, so Nix owns it instead of Customize Chrome.
  newTabPrefs = lib.recursiveUpdate
    (lib.optionalAttrs cfg.theme.enable {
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

  prefsFile = pkgs.writeText "helium-initial-preferences.json" (builtins.toJSON prefs);
  bookmarksFile = pkgs.writeText "helium-initial-bookmarks.json" (
    builtins.toJSON (bookmarksLib.toProfileJson cfg.initialBookmarks)
  );

  # Deep merge, config wins (`*`), then union the new-tab shortcut list so a
  # shortcut added in the browser (which the config cannot name, e.g. a
  # token-bearing URL) survives while the configured entries are enforced.
  mergePrefs = pkgs.writeText "helium-merge-preferences.jq" ''
    . as $live
    | $seed[0] as $seed
    | ($live * $seed)
    | if ($seed.custom_links.list? | type) == "array"
      then .custom_links.list =
        ($seed.custom_links.list
         + ($live.custom_links.list? // []
            | map(select(.url as $u | $seed.custom_links.list | all(.url != $u)))))
      else . end
  '';

  # Once a profile exists, Chromium keeps the display name and avatar in
  # `Local State.profile.info_cache.Default`; `profile.name`/`profile.avatar_index`
  # in Preferences are only the first-run defaults. Apply both so the config can
  # actually rename an existing profile.
  identity =
    let
      profilePrefs = lib.attrByPath [ "profile" ] { } cfg.initialPrefs;
    in
    (lib.optionalAttrs (lib.isAttrs profilePrefs && profilePrefs ? name) {
      name = profilePrefs.name;
    })
    // (
      lib.optionalAttrs (lib.isAttrs profilePrefs && profilePrefs ? avatar_index) {
        avatar_icon = "chrome://theme/IDR_PROFILE_AVATAR_${toString profilePrefs.avatar_index}";
      }
    );

  mergeLocalState = pkgs.writeText "helium-merge-local-state.jq" ''
    $identity as $id
    | (if $id | has("name")
       then .profile.info_cache.Default.name = $id.name
            | .profile.info_cache.Default.is_using_default_name = false
       else . end)
    | (if $id | has("avatar_icon")
       then .profile.info_cache.Default.avatar_icon = $id.avatar_icon
            | .profile.info_cache.Default.is_using_default_avatar = false
       else . end)
  '';

  writeFreshPrefs = ''
    $DRY_RUN_CMD mkdir -p "$profile/Default"
    $DRY_RUN_CMD chmod 0700 "$profile" "$profile/Default"
    $DRY_RUN_CMD cp ${prefsFile} "$profile/Default/Preferences"
    $DRY_RUN_CMD chmod 0600 "$profile/Default/Preferences"
  '';

  # Chromium owns `Default/Preferences` once the profile exists. With
  # `applyToExistingProfile` the config re-asserts its keys on every activation
  # (keys it does not own are left alone), but only while Helium is not running:
  # it keeps the file in memory and overwrites it on exit.
  writePrefs =
    if !cfg.applyToExistingProfile then
      ''
        if [ ! -e "$profile/Default/Preferences" ]; then
          ${writeFreshPrefs}
        fi
      ''
    else
      ''
        if [ ! -e "$profile/Default/Preferences" ]; then
          ${writeFreshPrefs}
        elif ${pkgs.procps}/bin/pgrep -x helium >/dev/null 2>&1; then
          echo "helium: profile prefs not applied while Helium is running; close it and re-run the activation" >&2
        else
          tmp="$profile/Default/Preferences.hm-new"
          if ${pkgs.jq}/bin/jq --slurpfile seed ${prefsFile} -f ${mergePrefs} \
              "$profile/Default/Preferences" > "$tmp" && [ -s "$tmp" ]
          then
            $DRY_RUN_CMD chmod 0600 "$tmp"
            $DRY_RUN_CMD mv "$tmp" "$profile/Default/Preferences"
          else
            rm -f "$tmp"
            echo "helium: could not merge profile prefs; the profile was left untouched" >&2
          fi
          rm -f "$tmp"
          ${lib.optionalString (identity != { }) ''
            if [ -e "$profile/Local State" ]; then
              lsTmp="$profile/Local State.hm-new"
              if ${pkgs.jq}/bin/jq --argjson identity ${
                lib.escapeShellArg (builtins.toJSON identity)
              } -f ${mergeLocalState} "$profile/Local State" > "$lsTmp" && [ -s "$lsTmp" ]
              then
                $DRY_RUN_CMD chmod 0600 "$lsTmp"
                $DRY_RUN_CMD mv "$lsTmp" "$profile/Local State"
              else
                rm -f "$lsTmp"
                echo "helium: could not update the profile identity in Local State" >&2
              fi
              rm -f "$lsTmp"
            fi
          ''}
        fi
      '';

  seedScript =
    ''
      profile=${lib.escapeShellArg cfg.profileDir}
    ''
    + lib.optionalString seedPrefs writePrefs
    + lib.optionalString seedBookmarks ''
      if [ ! -e "$profile/Default/Bookmarks" ]; then
        $DRY_RUN_CMD mkdir -p "$profile/Default"
        $DRY_RUN_CMD chmod 0700 "$profile" "$profile/Default"
        $DRY_RUN_CMD cp ${bookmarksFile} "$profile/Default/Bookmarks"
        $DRY_RUN_CMD chmod 0600 "$profile/Default/Bookmarks"
      fi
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
    home.packages = [ package ] ++ lib.optional cfg.remoteDebugging.enable cdpMcp;

    # Exposed for the opencode MCP registration; null when the port is off.
    my.programs.helium.remoteDebugging.mcpPackage =
      lib.mkIf cfg.remoteDebugging.enable cdpMcp;

    # modules/home/user-defaults.nix assigns these keys unconditionally from
    # `flake.config.defaults.browser`, so an opt-in override has to be mkForce'd.
    xdg.mimeApps.defaultApplications =
      lib.mkIf cfg.defaultBrowser (lib.mapAttrs (_: lib.mkForce) browserHandlers);

    home.activation.seedHeliumProfile = lib.mkIf (seedPrefs || seedBookmarks) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] seedScript
    );

    # Runs on every activation (idempotent): the CDM path and hint must exist
    # before the next Helium start, and a package bump changes the version.
    home.activation.seedHeliumWidevine = lib.mkIf cfg.widevine.enable (
      lib.hm.dag.entryAfter [ "writeBoundary" ] widevineScript
    );
  };
}
