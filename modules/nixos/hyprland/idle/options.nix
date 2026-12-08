{ lib, ... }:
{
  options.my.desktop.hyprland.idle = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable hypridle idle daemon for auto-lock and suspend on inactivity.";
    };
    lockTimeout = lib.mkOption {
      type = lib.types.int;
      default = 300;
      example = 600;
      description = "Seconds of inactivity before locking the screen (0 to disable).";
    };
    dpmsTimeout = lib.mkOption {
      type = lib.types.int;
      default = 600;
      example = 900;
      description = ''
        Seconds of inactivity before turning off displays via DPMS (0 to disable).
        Gated by `nightWindow` when that is enabled.
      '';
    };
    suspendTimeout = lib.mkOption {
      type = lib.types.int;
      default = 900;
      example = 1800;
      description = ''
        Seconds of inactivity before suspending the system (0 to disable).
        Gated by `nightWindow` when that is enabled.
      '';
    };
    nightWindow = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Only power off displays (`dpmsTimeout`) and suspend (`suspendTimeout`)
          inside a night window. hypridle has no time conditions, so its
          on-timeout commands go through a wall-clock gate instead: outside
          `start`-`end` those two actions are skipped and the host stays on the
          lock screen. `lockTimeout` is never gated, so the session always locks.
        '';
      };
      start = lib.mkOption {
        type = lib.types.strMatching "[0-2][0-9]:[0-5][0-9]";
        default = "22:00";
        example = "23:30";
        description = "Local time the night window opens (HH:MM, 24-hour, zero-padded).";
      };
      end = lib.mkOption {
        type = lib.types.strMatching "[0-2][0-9]:[0-5][0-9]";
        default = "07:00";
        example = "06:30";
        description = ''
          Local time the night window closes (HH:MM, 24-hour, zero-padded).
          May be earlier than `start`, which makes the window cross midnight.
          Must differ from `start`.
        '';
      };
    };
  };
}
