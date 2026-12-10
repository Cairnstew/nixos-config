# remote.nix — VS Code Remote-SSH wiring for the tailnet.
#
# Remote-SSH keeps its host list in a plain OpenSSH config file, and its
# "Add New SSH Host…" wizard appends to `remote.SSH.configFile` (default
# `~/.ssh/config`). Here `~/.ssh/config` is a read-only Home Manager symlink
# into /nix/store, so the wizard cannot persist a host and any hand edit is
# lost at the next activation. This module points the extension at a *mutable*
# user-owned file and adds that file to `my.services.ssh.includes`, so hosts the
# wizard saves are also usable from a terminal.
#
# The mutable file is seeded once (never rewritten) with an absolute Include of
# the tailscale-managed host list, which the NixOS `tailscale-ssh-config` unit
# regenerates at boot / on refresh. Keeping the Include absolute matters: the
# extension resolves relative Includes against the including file, while
# OpenSSH resolves them against ~/.ssh — an absolute path means one file that
# both parsers read the same way.
{ config, lib, pkgs, ... }:
let
  cfg = config.my.programs.vscode;
  remote = cfg.remote;
  sshDir = "${config.home.homeDirectory}/.ssh";
in
{
  options.my.programs.vscode.remote = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Remote-SSH wiring: a writable host file that imports the tailscale host
        list, plus the connection settings the extension needs on NixOS.
      '';
    };

    configFile = lib.mkOption {
      type = lib.types.str;
      default = "${sshDir}/config.d/vscode";
      description = ''
        Mutable SSH config file Remote-SSH reads and its wizard writes.
        Must be writable; it is seeded once on activation and never rewritten.
        When it lives under `~/.ssh`, it is also added to
        `my.services.ssh.includes` so terminal `ssh` resolves wizard hosts.
      '';
    };

    connectTimeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 15;
      description = "`remote.SSH.connectTimeout` in seconds.";
    };

    defaultExtensions = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "jnoortheen.nix-ide"
        "mkhl.direnv"
        "ms-python.python"
        "ms-toolsai.jupyter"
      ];
      description = ''
        Extension IDs installed automatically on every SSH host
        (`remote.SSH.defaultExtensions`).
      '';
    };
  };

  config = lib.mkIf (cfg.enable && remote.enable) {
    my.services.ssh.includes =
      [ (lib.removePrefix "${sshDir}/" remote.configFile) ];

    my.programs.vscode.userSettings = {
      "remote.SSH.configFile" = remote.configFile;
      "remote.SSH.connectTimeout" = remote.connectTimeout;
      # Show the login terminal so a failed handshake is visible instead of a
      # silent "could not establish connection" toast.
      "remote.SSH.showLoginTerminal" = true;
      # The generated tailscale blocks already carry `ForwardAgent yes`; this
      # makes the extension honour it in the remote extension host.
      "remote.SSH.enableAgentForwarding" = true;
      "remote.SSH.defaultExtensions" = remote.defaultExtensions;
      # Every target is Linux (NixOS hosts and WSL), so never ask the
      # "select platform" question for a Windows-looking hostname.
      "remote.SSH.remotePlatform" = { "*" = "linux"; };
    };

    # Seed the mutable file exactly once. Rewriting it on every activation
    # would delete the hosts the Remote-SSH wizard added — the reason the file
    # exists. `printf` (not a heredoc) keeps the generated directives free of
    # the activation script's indentation.
    home.activation.vscodeRemoteSshConfig =
      config.lib.dag.entryAfter [ "writeBoundary" ] ''
        if [ ! -e "${remote.configFile}" ]; then
          ${pkgs.coreutils}/bin/mkdir -p ${sshDir}/config.d
          ${pkgs.coreutils}/bin/printf '%s\n' \
            '# VS Code Remote-SSH hosts — written by the Remote-SSH wizard.' \
            '# Seeded once by Home Manager; never rewritten, so wizard edits survive rebuilds.' \
            '# The tailscale-managed host list is imported here:' \
            'Include ${sshDir}/config.d/tailscale' > ${remote.configFile}
          ${pkgs.coreutils}/bin/printf '\n' >> ${remote.configFile}
          ${pkgs.coreutils}/bin/chmod 600 ${remote.configFile}
        fi
      '';
  };
}
