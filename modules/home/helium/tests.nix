# modules/home/helium/tests.nix
# L0 assertions. Helium is a user-scoped browser (no systemd unit, no port), so
# L1/L2 do not apply.
{ config, lib, ... }:
let
  cfg = config.my.programs.helium;

  bookmarksLib = import ../../nixos/helium/bookmarks.nix { inherit lib; };
  seedsProfile =
    cfg.initialPrefs != { }
    || cfg.initialBookmarks != [ ]
    || cfg.newTabBackground != null
    || cfg.newTabShortcuts != [ ];
  widevineManifest = "${cfg.widevine.package}/share/google/chrome/WidevineCdm/manifest.json";
in
{
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.flags == [ ] || cfg.package ? override;
        message = "my.programs.helium.flags requires a package exposing `.override { flags = …; }` (the default Helium derivation does).";
      }
      {
        assertion = lib.getName cfg.package == "helium";
        message = "my.programs.helium.package must be a Helium derivation (pname 'helium').";
      }
      {
        assertion = bookmarksLib.isWellFormed cfg.initialBookmarks;
        message = "my.programs.helium.initialBookmarks: every entry needs exactly one of `url` (a bookmark) or `children` (a folder).";
      }
      {
        assertion = seedsProfile == (config.home.activation ? seedHeliumProfile);
        message = "my.programs.helium: the profile seed runs only when `initialPrefs`, `initialBookmarks`, `newTabBackground` or `newTabShortcuts` is set (an empty activation script would be dead weight).";
      }
      {
        assertion = cfg.newTabBackground == null || builtins.pathExists cfg.newTabBackground;
        message = "my.programs.helium.newTabBackground: the file does not exist.";
      }
      {
        assertion = lib.all (s: s.title != "" && s.url != "") cfg.newTabShortcuts;
        message = "my.programs.helium.newTabShortcuts: every entry needs a non-empty `title` and `url`.";
      }
      {
        assertion =
          !cfg.widevine.enable
          || (
            builtins.pathExists widevineManifest
            && (builtins.fromJSON (builtins.readFile widevineManifest) ? version)
          );
        message = "my.programs.helium.widevine.package: expected share/google/chrome/WidevineCdm/manifest.json with a `version` (nixpkgs' widevine-cdm does).";
      }
      {
        assertion = !cfg.widevine.enable || (config.home.activation ? seedHeliumWidevine);
        message = "my.programs.helium.widevine.enable: the CDM activation script was not registered.";
      }
    ];
  };
}
