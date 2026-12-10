{ config, lib, pkgs, ... }:
let
  inherit (lib) mkIf mkMerge;
  cfg = config.my.services.tailscale;
in
{
  config = mkIf cfg.enable (mkMerge [
    # ── Core VPN ──────────────────────────────────────────────────────────────
    {
      services.tailscale = {
        enable = true;
        openFirewall = cfg.openFirewall;
        authKeyFile = config.age.secrets.tailscale-authkey.path;
        extraUpFlags =
          [ "--accept-dns=true" ]
          ++ lib.optional (cfg.tags != [ ]) "--advertise-tags=${lib.concatStringsSep "," cfg.tags}"
          ++ lib.optional cfg.exitNode "--advertise-exit-node"
          ++ lib.optional cfg.acceptRoutes "--accept-routes"
          ++ lib.optional cfg.ssh.enable "--ssh";
      };

      networking.firewall.trustedInterfaces = [ "tailscale0" ];
      networking.networkmanager.dns = "systemd-resolved";
      environment.etc."resolv.conf".source = lib.mkForce "/run/systemd/resolve/stub-resolv.conf";
      services.resolved.enable = true;

      # Ensure tailscaled starts reliably
      systemd.services.tailscaled = {
        after = [ "network-pre.target" "systemd-resolved.service" ];
        wants = [ "network-pre.target" "systemd-resolved.service" ];
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = "5";
        };
      };

      # ── Tunnel MTU enforcement ──────────────────────────────────────────────
      # tailscaled owns tailscale0 and re-asserts its default MTU (1280) on
      # netmap updates (serve changes, tailscale-manager applies, reauth, …),
      # silently reverting a boot-time `ip link set mtu`. On MTU-constrained
      # paths that reverts to blackholing large TCP packets while small
      # userspace probes (`tailscale ping`) still work — the box looks "up"
      # but every real connection times out. So we re-apply the MTU:
      #   • whenever tailscaled (re)starts (partOf + wantedBy), and
      #   • periodically via a timer, in case tailscaled re-asserts 1280
      #     without a service restart.
      systemd.services.tailscale-mtu = mkIf (cfg.mtu != null) {
        description = "Set Tailscale tunnel MTU";
        after = [ "tailscaled.service" ];
        wants = [ "tailscaled.service" ];
        wantedBy = [ "tailscaled.service" ];
        partOf = [ "tailscaled.service" ];
        serviceConfig = {
          Type = "oneshot";
          Restart = "on-failure";
          RestartSec = "10";
        };
        script = ''
          for i in $(seq 1 30); do
            if [ -f /sys/class/net/tailscale0/mtu ]; then
              ${pkgs.iproute2}/bin/ip link set dev tailscale0 mtu ${toString cfg.mtu}
              if [ "$(cat /sys/class/net/tailscale0/mtu)" = "${toString cfg.mtu}" ]; then
                exit 0
              fi
            fi
            sleep 1
          done
          echo "tailscale0 did not reach MTU ${toString cfg.mtu}" >&2
          exit 1
        '';
      };

      systemd.timers.tailscale-mtu = mkIf (cfg.mtu != null) {
        description = "Re-assert Tailscale tunnel MTU (tailscaled can silently reset it)";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = cfg.mtuReassertInterval;
          OnUnitActiveSec = cfg.mtuReassertInterval;
          Persistent = true;
        };
      };

      # tailscale-manager needs tailscaled active before it can reach the API
      systemd.services.tailscale-manager = mkIf config.my.services.tailscale.manager.enable {
        after = [ "tailscaled.service" ];
        wants = [ "tailscaled.service" ];
        # terraform must be initialized before apply can run
        preStart = ''
          ${config.services.tailscale-manager.package}/bin/tailscale-manager init
        '';
      };
    }

    # ── SSH config generation (live from tailscale status) ────────────────────
    (mkIf cfg.ssh.enable {

      users.users.${cfg.ssh.user}.openssh.authorizedKeys.keyFiles =
        lib.optional (cfg.ssh.publicKeyPath != null) cfg.ssh.publicKeyPath;

      home-manager.users.${cfg.ssh.user} = {
        my.services.ssh = {
          enable = true;
          includes = [ "config.d/tailscale" ];
        };
      };

      # Runtime SSH config generator — fetches live device list from tailscale
      # status. Bounded wait so a boot-time race with tailscaled produces a
      # retry instead of a header-only file (2026-12-10: the oneshot ran in the
      # same second tailscaled came up without network, wrote 141 bytes, exited
      # 0, and RemainAfterExit meant it never ran again). The companion timer
      # refreshes the list so devices that come online later still appear.
      systemd.services.tailscale-ssh-config = {
        description = "Generate SSH config from live tailscale device list";
        after = [ "tailscaled.service" "network-online.target" ];
        wants = [ "tailscaled.service" "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          # Inactive after exit so the timer can re-run it.
          RemainAfterExit = false;
          ExecStartPre = pkgs.writeShellScript "tailscale-ssh-config-wait" ''
            set -eu
            for _ in $(${pkgs.coreutils}/bin/seq 1 30); do
              if ${pkgs.tailscale}/bin/tailscale status --json > /dev/null 2>&1; then
                exit 0
              fi
              ${pkgs.coreutils}/bin/sleep 2
            done
            echo "tailscale API not reachable yet; the timer will retry" >&2
            exit 1
          '';
          ExecStart =
            let
              sshKey = if cfg.ssh.identityFile != null then toString cfg.ssh.identityFile else "";
            in
            pkgs.writeShellScript "tailscale-ssh-config" ''
              set -euo pipefail

              SSH_DIR="/home/${cfg.ssh.user}/.ssh/config.d"
              SSH_FILE="$SSH_DIR/tailscale"
              SSH_KEY="${sshKey}"
              EXTRA="${cfg.ssh.extraHostConfig}"

              mkdir -p "$SSH_DIR"
              # This unit runs as root, so a directory it creates is root:root —
              # which makes the user-owned `config.d/vscode` seed in Home
              # Manager's activation fail with EACCES ("Permission denied") and
              # abort home-manager-<user>.service, failing the whole switch with
              # status 4 (2026-12-10 on desktop). Hand the directory back to its
              # owner on every run so both writers agree, including hosts where
              # an earlier generation already created it as root.
              chown "${cfg.ssh.user}" "$SSH_DIR"

              cat > "$SSH_FILE" << 'EOF'
              # BEGIN tailscale-managed — generated from live tailscale status
              # Do not edit manually. Regenerate: systemctl start tailscale-ssh-config

              EOF

              # No `|| true`: a failed query must fail the unit so the timer
              # (and the ExecStartPre gate) retry instead of leaving an empty
              # host list that looks healthy.
              TS_STATUS=$(${pkgs.tailscale}/bin/tailscale status --json)

              # One block per device, keyed by its short MagicDNS name. Offline
              # peers are skipped — the timer picks them up when they return.
              # Only Linux peers are kept: VS Code is told
              # `remotePlatform = { "*" = "linux"; }` (iPhones have no SSH
              # server; Windows hosts would be misdetected).
              echo "$TS_STATUS" | ${pkgs.jq}/bin/jq \
                --arg key "$SSH_KEY" \
                --arg extra "$EXTRA" -r '
                def clean: rtrimstr(".");
                def short: split(".")[0];
                def identityBlock:
                  if $key != "" then
                    "  IdentityFile \($key)",
                    "  IdentitiesOnly yes"
                  else empty end;
                [.Self, (.Peer // {})[]] | .[] |
                  select(. != null and .Online and .DNSName != null and .DNSName != "") |
                  select((.OS // "") == "linux") |
                  "Host \(.DNSName | short)",
                  "  HostName \(.DNSName | clean)",
                  identityBlock,
                  (if $extra != "" then "  \($extra)" else "" end),
                  ""
              ' >> "$SSH_FILE"

              chmod 644 "$SSH_FILE"
            '';
        };
      };

      # Refresh the generated host list without a reboot: new devices, and
      # peers that were offline at boot, appear within one interval.
      systemd.timers.tailscale-ssh-config = {
        description = "Refresh the tailscale SSH host list";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          Unit = "tailscale-ssh-config.service";
          OnBootSec = "15min";
          OnUnitActiveSec = "15min";
        };
      };
    })
  ]);
}
