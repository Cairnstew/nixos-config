# modules/nixos/helium/config.nix
{ config, lib, ... }:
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

  # Locked policies: user policies plus force-installed extensions and the
  # managed bookmark folder, merged so a user-supplied ExtensionSettings entry
  # keeps its per-extension overrides.
  managed = cfg.policies // lib.optionalAttrs (cfg.extensions != [ ]) {
    ExtensionSettings = (cfg.policies.ExtensionSettings or { }) // lib.genAttrs cfg.extensions (_: {
      installation_mode = "force_installed";
      update_url = "https://clients2.google.com/service/update2/crx";
    });
  } // lib.optionalAttrs (cfg.bookmarks != [ ]) {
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
    ShowHomeButton = true;
  } // lib.optionalAttrs (cfg.bookmarksBar != null) {
    BookmarkBarEnabled = cfg.bookmarksBar;
  };
in
{
  environment.etc = lib.mkMerge [
    (lib.mkIf (managed != { }) {
      "chromium/policies/managed/helium.json".text = builtins.toJSON managed;
    })
    (lib.mkIf (recommended != { }) {
      "chromium/policies/recommended/helium.json".text = builtins.toJSON recommended;
    })
  ];
}
