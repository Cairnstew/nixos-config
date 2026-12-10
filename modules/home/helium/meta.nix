{
  name = "helium";
  description = "Helium browser (Chromium-based, no Google services) with declarative flags, Chrome Enterprise policies, force-installed extensions and optional Widevine DRM.";
  category = "programs";
  tags = [ "browser" "helium" "chromium" "web" "drm" "widevine" ];
  provides = [ "my.programs.helium" ];
  expects = [ "flake.inputs.helium" ];
  complexity = "simple";
  tested = true;
  maintainer = "seanc";

  # Chromium-based: no userChrome/userContent hook, and Helium's own UI chrome
  # is not palette-driven, so there is no repo-palette surface to own.
  theme = {
    kind = "gui";
    mechanism = "none";
    reason = "Chromium-based browser: no userChrome/userContent hook and no palette-driven UI surface.";
  };

  upstream = {
    repo = "github:oxcl/nix-flake-helium-browser";
    mode = "wrapped";
    flakeInput = "helium";
  };
}
