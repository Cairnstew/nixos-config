# modules/nixos/helium/tests.nix
# L0 only: this module writes policy files, it runs no service and opens no port.
{ config, lib, ... }:
let
  cfg = config.my.programs.helium;

  etc = config.environment.etc;
  managedPath = "chromium/policies/managed/helium.json";
  recommendedPath = "chromium/policies/recommended/helium.json";

  managedText =
    if builtins.hasAttr managedPath etc then (builtins.getAttr managedPath etc).text else "";
  recommendedText =
    if builtins.hasAttr recommendedPath etc then (builtins.getAttr recommendedPath etc).text else "";

  isExtensionId = id: builtins.stringLength id == 32 && builtins.match "[a-p]+" id != null;

  bookmarksLib = import ./bookmarks.nix { inherit lib; };
  managedBookmarks = (builtins.fromJSON managedText).ManagedBookmarks or [ ];
in
{
  assertions = [
    {
      assertion = lib.all isExtensionId cfg.extensions;
      message = "my.programs.helium.extensions: every entry must be a Chrome Web Store extension ID (32 chars, a-p).";
    }
    {
      assertion =
        lib.intersectLists (builtins.attrNames cfg.policies) (builtins.attrNames cfg.recommendedPolicies) == [ ];
      message = "my.programs.helium: a policy is set in both `policies` and `recommendedPolicies`. Managed wins, so pick one — managed for enforcement, recommended for a default.";
    }
    {
      assertion =
        cfg.extensions == [ ]
        || lib.all
          (
            id: builtins.hasAttr id (builtins.fromJSON managedText).ExtensionSettings
          )
          cfg.extensions;
      message = "my.programs.helium.extensions: the managed policy file is missing an ExtensionSettings entry.";
    }
    {
      assertion =
        cfg.defaultSearch == null
        || lib.hasInfix "{searchTerms}" (builtins.fromJSON recommendedText).DefaultSearchProviderSearchURL;
      message = "my.programs.helium.defaultSearch: the recommended policy file has no valid search URL.";
    }
    {
      assertion = cfg.bookmarksBar == null || (builtins.fromJSON recommendedText) ? BookmarkBarEnabled;
      message = "my.programs.helium.bookmarksBar: the recommended policy file is missing BookmarkBarEnabled.";
    }
    {
      assertion = bookmarksLib.isWellFormed cfg.bookmarks;
      message = "my.programs.helium.bookmarks: every entry needs exactly one of `url` (a bookmark) or `children` (a folder).";
    }
    {
      assertion =
        cfg.bookmarks == [ ]
        || ((builtins.head managedBookmarks).toplevel_name or null) == cfg.bookmarksFolder;
      message = "my.programs.helium.bookmarks: the managed policy file is missing the `toplevel_name` element that opens the ManagedBookmarks list.";
    }
  ];
}
