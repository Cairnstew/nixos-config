# modules/nixos/profiles/system/workstation.nix
# Workstation profile for desktop/laptop systems
{ config, lib, pkgs, flake, ... }:
let
  cfg = config.my.profiles.workstation;
  # Get preferences from flake config for defaults
  prefs = flake.config.preferences or { };
  inherit (flake.config.me) username;

  # Repo packages (`packages/`) are perSystem outputs, not nixpkgs attributes.
  selfPkgs = flake.inputs.self.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  config = lib.mkIf cfg.enable {
    # ── Audio & Media ─────────────────────────────────────────────────────
    # mkDefault true: Workstations typically need audio/bluetooth
    # Override when: Headless workstation or audio handled differently
    my.system.audio.enable = lib.mkDefault true;
    my.system.bluetooth.enable = lib.mkDefault true;

    # ── Input/Output ───────────────────────────────────────────────────────
    # mkDefault for printing: Most workstations need printer support
    # Override when: No printers used or CUPS not desired
    services.printing.enable = lib.mkDefault true;

    # Keyboard layout from preferences (defaults to GB)
    # Override when: Different regional layout needed
    services.xserver.xkb.layout = lib.mkDefault (prefs.keyboardLayout or "us");

    # ── Common workstation programs ────────────────────────────────────────
    # mkAfter for packages: Core GUI apps for daily use. mkDefault was dropped
    # silently by common.nix's plain environment.systemPackages list (priority
    # 1000 beats priority 100); mkAfter merges this list instead of losing it.
    # Override when: Different browser/office suite preferred, or minimal setup
    environment.systemPackages = lib.mkAfter (with pkgs; [
      thunderbird
      libreoffice
    ]);

    # ── Defaults ───────────────────────────────────────────────────────────
    # mkDefault true: Common workstation apps/services
    # Override when: Not using Docker or Tailscale
    # Renamed from my.programs.spotify (firewall shim) — now my.services.spotify
    my.services.spotify.enable = lib.mkDefault true;
    my.programs.tor-browser.enable = lib.mkDefault true;
    my.virtualisation.docker.enable = lib.mkDefault true;
    # Duplicate of common.nix my.services.tailscale.enable (same mkDefault) — removed (G12)

    # ── Browsers ───────────────────────────────────────────────────────────
    # Helium (Chromium/ungoogled-based) is configured once for every
    # workstation: system policies on this side because Helium only reads
    # /etc/chromium/policies/… (modules/nixos/helium/README.md), the browser
    # itself installed per-user by the home module (below).
    my.programs.helium = {
      bookmarksBar = lib.mkDefault false;
      # Helium has no password manager and no sync, so 1Password is
      # force-installed by policy instead. It must be a pinned CRX, not a Web
      # Store ID: Helium's extension updater omits `prodversion`, the store
      # answers `status="noupdate"`, so a Web Store force-install installs
      # nothing (GOTCHAS.md). The pinned CRX keeps the store extension ID, so
      # 1Password's native messaging host still matches.
      pinnedExtensions = lib.mkDefault [ selfPkgs.onepassword-extension ];
    };

    # ── Home Manager program defaults ─────────────────────────────────────
    home-manager.users.${username}.my.programs = {
      spotify.enable = lib.mkDefault true;
      helium = {
        enable = lib.mkDefault true;
        # Chromium's cookie crypto backend. Needs a libsecret provider
        # (`services.gnome.gnome-keyring`, only enabled by the GNOME desktop
        # profile); without one Helium falls back to its built-in basic store,
        # so the flag is inert but harmless on the Hyprland hosts.
        flags = lib.mkDefault [ "--password-store=gnome-libsecret" ];
      };
      discord.tui = {
        enable = lib.mkDefault false;
      };
    };
  };
}
