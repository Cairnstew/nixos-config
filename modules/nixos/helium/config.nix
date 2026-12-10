# modules/nixos/helium/config.nix
{ config, lib, pkgs, ... }:
let
  cfg = config.my.programs.helium;

  bookmarksLib = import ./bookmarks.nix { inherit lib; };

  # Search-engine presets: Chromium wants a search URL and (optionally) an
  # OpenSearch-compatible suggest URL. Engines without a compatible endpoint
  # simply omit `suggestUrl` — suggestions are then disabled, search still works.
  searchPresets = {
    duckduckgo = {
      name = "DuckDuckGo";
      searchUrl = "https://duckduckgo.com/?q={searchTerms}";
      suggestUrl = "https://duckduckgo.com/ac/?q={searchTerms}&type=list";
    };
    startpage = {
      name = "Startpage";
      searchUrl = "https://www.startpage.com/sp/search?query={searchTerms}";
      suggestUrl = "https://www.startpage.com/osuggestions?q={searchTerms}";
    };
    brave = {
      name = "Brave Search";
      searchUrl = "https://search.brave.com/search?q={searchTerms}";
      suggestUrl = "https://search.brave.com/api/suggest?q={searchTerms}&rich=true";
    };
    kagi = {
      name = "Kagi";
      searchUrl = "https://kagi.com/search?q={searchTerms}";
    };
    google = {
      name = "Google";
      searchUrl = "https://www.google.com/search?q={searchTerms}";
      suggestUrl = "https://www.google.com/complete/search?client=chrome&q={searchTerms}";
    };
    ecosia = {
      name = "Ecosia";
      searchUrl = "https://www.ecosia.org/search?q={searchTerms}";
    };
    qwant = {
      name = "Qwant";
      searchUrl = "https://www.qwant.com/?q={searchTerms}&t=web";
    };
  };

  # Locked policies: user policies plus force-installed extensions (Web Store
  # IDs and pinned CRXs) and the managed bookmark folder. User-supplied
  # per-extension overrides survive, but an explicit option wins for the ID it
  # owns.
  #
  # Pinned CRXs get a generated update manifest written next to the policy
  # files, served to Chromium over `file://` — the only local channel accepted
  # for `update_url` (verified: it installs into
  # `<profile>/Default/Extensions/<id>/<version>_0/` with the store ID intact).
  #
  # The manifest is `environment.etc.<…>.source` (a derivation, so it may
  # reference the CRX store path) and the policy JSON points at the /etc path —
  # `environment.etc.<…>.text` is forbidden from containing store paths.
  pinnedExtensions = map
    (pkg: {
      id = pkg.id;
      etcPath = "chromium/policies/managed/extension-${pkg.id}-update.xml";
      manifest = pkgs.writeText "helium-${pkg.id}-update.xml" ''
        <?xml version="1.0" encoding="UTF-8"?>
        <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0">
          <app appid="${pkg.id}">
            <updatecheck codebase="file://${pkg}" version="${pkg.version}"/>
          </app>
        </gupdate>
      '';
    })
    cfg.pinnedExtensions;

  pinnedSettings = lib.listToAttrs (
    map
      (e: lib.nameValuePair e.id {
        installation_mode = "force_installed";
        update_url = "file:///etc/${e.etcPath}";
      })
      pinnedExtensions
  );

  webstoreSettings = lib.genAttrs cfg.extensions (_: {
    installation_mode = "force_installed";
    update_url = "https://clients2.google.com/service/update2/crx";
  });

  extensionSettings =
    (cfg.policies.ExtensionSettings or { }) // webstoreSettings // pinnedSettings;

  managed = cfg.policies
    // lib.optionalAttrs (extensionSettings != { }) {
    ExtensionSettings = extensionSettings;
  }
    // lib.optionalAttrs (cfg.bookmarks != [ ]) {
    ManagedBookmarks = bookmarksLib.toManagedPolicy cfg.bookmarksFolder cfg.bookmarks;
  };

  searchPolicies =
    if cfg.defaultSearch == null then
      { }
    else
      let
        engine = searchPresets.${cfg.defaultSearch};
      in
      {
        DefaultSearchProviderEnabled = true;
        DefaultSearchProviderName = engine.name;
        DefaultSearchProviderSearchURL = engine.searchUrl;
      }
      // lib.optionalAttrs (engine ? suggestUrl) {
        DefaultSearchProviderSuggestURL = engine.suggestUrl;
      };

  recommended = cfg.recommendedPolicies // searchPolicies // lib.optionalAttrs (cfg.homepage != null) {
    HomepageLocation = cfg.homepage;
    # `HomepageLocation` only sets the URL; without this the homepage is still
    # the New Tab Page, and Chromium documents that HomepageLocation then has
    # no effect. The two always travel together.
    HomepageIsNewTabPage = false;
    ShowHomeButton = true;
  } // lib.optionalAttrs (cfg.bookmarksBar != null) {
    BookmarkBarEnabled = cfg.bookmarksBar;
  };
in
{
  # The Web Store channel is silently broken in Helium (no `prodversion` in the
  # updater's manifest request -> `status="noupdate"`), so say so instead of
  # leaving a policy that installs nothing.
  warnings = lib.optional (cfg.extensions != [ ]) ''
    my.programs.helium.extensions is set, but Helium's extension updater requests
    the Web Store manifest without a `prodversion` and the store answers
    `status="noupdate"` — no extension is installed. Use
    my.programs.helium.pinnedExtensions instead (see GOTCHAS.md).
  '';

  environment.etc = lib.mkMerge (
    [
      (lib.mkIf (managed != { }) {
        "chromium/policies/managed/helium.json".text = builtins.toJSON managed;
      })
      (lib.mkIf (recommended != { }) {
        "chromium/policies/recommended/helium.json".text = builtins.toJSON recommended;
      })
    ]
    ++ map (e: { ${e.etcPath}.source = e.manifest; }) pinnedExtensions
  );
}
