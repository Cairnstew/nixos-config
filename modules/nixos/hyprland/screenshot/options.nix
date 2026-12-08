{ lib, ... }:
{
  options.my.desktop.hyprland.screenshot = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable screenshot tools (grim + slurp) with SHIFT+Print (region to file and clipboard) and Print (full screen to file) keybinds.";
    };
    directory = lib.mkOption {
      type = lib.types.str;
      default = "~/Pictures";
      description = "Directory where both region and full-screen captures are written (region captures are also copied to the clipboard).";
    };
  };
}
