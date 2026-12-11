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

  # Chromium-based: no userChrome/userContent hook, but the new-tab page renders
  # `Default/background.jpg`, so theme.nix generates a solid palette-coloured
  # wallpaper and rewrites it on every activation.
  theme = {
    kind = "gui";
    mechanism = "generated";
    file = "theme.nix";
  };

  upstream = {
    repo = "github:oxcl/nix-flake-helium-browser";
    mode = "wrapped";
    flakeInput = "helium";
  };
}
