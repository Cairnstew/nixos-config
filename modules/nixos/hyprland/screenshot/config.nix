{ config, lib, pkgs, ... }:
let
  cfg = config.my.desktop.hyprland;
  ssCfg = cfg.screenshot;
  homeDir = config.users.users.${cfg.user}.home or "/home/${cfg.user}";
  # The keybinds expand `~` in their shell, but systemd-tmpfiles does not.
  absDir =
    if ssCfg.directory == "~" then
      homeDir
    else if lib.hasPrefix "~/" ssCfg.directory then
      "${homeDir}/${lib.removePrefix "~/" ssCfg.directory}"
    else
      ssCfg.directory;
in
{
  config = lib.mkIf (cfg.enable && ssCfg.enable) {
    environment.systemPackages = with pkgs; [ grim slurp ];

    systemd.tmpfiles.rules = [
      "d ${absDir} 0755 ${cfg.user} users -"
    ];
  };
}
