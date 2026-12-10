# modules/nixos/helium/options.nix
# System-level defaults for the Helium browser (and, because the directory is
# shared, for any other Chromium-family browser installed on the host).
#
# Why this is a NixOS module and not part of modules/home/helium: Helium only
# reads policies from /etc/chromium/policies/{managed,recommended} — verified
# with strace (it never opens a path under $XDG_CONFIG_HOME) — and a Home
# Manager module cannot write /etc.
{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  # Shared with modules/home/helium so both bookmark channels take one shape.
  bookmarks = import ./bookmarks.nix { inherit lib; };
in
{
  options.my.programs.helium = {
    policies = mkOption {
      type = types.attrsOf types.anything;
      default = { };
      example = lib.literalExpression ''
        {
          "BrowserSignin" = 0;
          "SyncDisabled" = true;
          "SafeBrowsingProtectionLevel" = 1;
        }
      '';
      description = ''
        Chrome Enterprise policies **locked** for the user, written to
        `/etc/chromium/policies/managed/helium.json`.

        These cannot be overridden from the browser UI. Prefer
        {option}`my.programs.helium.recommendedPolicies` for ordinary defaults.
        Policy list: <https://chromeenterprise.google/policies/>.
      '';
    };

    recommendedPolicies = mkOption {
      type = types.attrsOf types.anything;
      default = { };
      example = lib.literalExpression ''
        {
          "BackgroundModeEnabled" = false;
          "DnsOverHttpsMode" = "automatic";
        }
      '';
      description = ''
        Policies written to `/etc/chromium/policies/recommended/helium.json`.
        They act as defaults the user can still change in the browser.
      '';
    };

    extensions = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = lib.literalExpression ''[ "aeblfdkhhhdcdjpifhhbdiojplfjncoa" ]'';
      description = ''
        Chrome Web Store extension IDs force-installed through the
        `ExtensionSettings` policy (Helium proxies installs via its own
        extension service). The ID is the 32-character `[a-p]` string in the
        extension's store URL.

        **This does not install anything in Helium.** Its extension updater asks
        the store for an update manifest without a `prodversion`, the store
        answers `status="noupdate"`, and the extension never downloads (see
        GOTCHAS.md). Use {option}`my.programs.helium.pinnedExtensions` for
        Helium; this option still works for other Chromium-family browsers that
        share `/etc/chromium/policies`.
      '';
    };

    pinnedExtensions = mkOption {
      type = types.listOf types.package;
      default = [ ];
      example = lib.literalExpression "[ self.packages.\${system}.onepassword-extension ]";
      description = ''
        Extensions installed from a **pinned CRX in the Nix store**,
        force-installed through `ExtensionSettings` with a `file://` update
        manifest.

        This is the channel that works in Helium: the CRX is fetched at build
        time, installed from the store, keeps its Web Store extension ID (so
        allow-lists such as 1Password's native messaging host still match) and
        updates whenever the pin is bumped.

        Each package must expose `id` (the Web Store ID) and `version` — a
        `fetchurl` with `passthru.id` and a `version` does exactly that, see
        `packages/onepassword-extension.nix`.
      '';
    };

    homepage = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "https://nixos.org";
      description = ''
        Home button target (`HomepageLocation`, plus `HomepageIsNewTabPage =
        false` and `ShowHomeButton = true`), as recommended policies. The
        new-tab-page opt-out is required: without it the home page stays the New
        Tab Page and `HomepageLocation` has no effect. Leave unset to keep
        Helium's new-tab page.
      '';
    };

    defaultSearch = mkOption {
      type = types.nullOr (
        types.enum [
          "duckduckgo"
          "startpage"
          "brave"
          "kagi"
          "google"
          "ecosia"
          "qwant"
        ]
      );
      default = null;
      description = ''
        Default search engine, applied as recommended `DefaultSearchProvider*`
        policies. For an engine not listed here, set the
        `DefaultSearchProvider*` policies yourself via
        {option}`my.programs.helium.recommendedPolicies`.
      '';
    };

    bookmarksBar = mkOption {
      type = types.nullOr types.bool;
      default = null;
      description = ''
        Whether the bookmarks bar is shown (`BookmarkBarEnabled`), as a
        recommended policy.
      '';
    };

    bookmarks = mkOption {
      type = bookmarks.type;
      default = [ ];
      example = lib.literalExpression ''
        [
          { name = "NixOS"; url = "https://nixos.org/"; }
          {
            name = "Docs";
            children = [
              { name = "Nixpkgs"; url = "https://github.com/NixOS/nixpkgs"; }
            ];
          }
        ]
      '';
      description = ''
        Bookmarks pinned into a read-only **Managed bookmarks** folder
        (`ManagedBookmarks` policy). Every entry is created with
        `"unmodifiable": "managed"`: it cannot be edited or deleted from the
        browser, and it reappears in every profile — including an existing one,
        which is why this is the channel to use for reference links.

        This is the *only* bookmark channel that reaches a profile that already
        exists. For editable, user-owned bookmarks on a fresh profile see
        {option}`my.programs.helium.initialBookmarks` in `modules/home/helium`.
      '';
    };

    bookmarksFolder = mkOption {
      type = types.str;
      default = "Managed bookmarks";
      description = ''
        Title of the folder {option}`my.programs.helium.bookmarks` is pinned
        under (`toplevel_name`). Ignored when `bookmarks` is empty.
      '';
    };
  };
}
