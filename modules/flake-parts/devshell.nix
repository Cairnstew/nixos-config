# =============================================================================
# devshell.nix — Repository dev shell
# =============================================================================
# Purpose: `nix develop` / direnv gives an agent or contributor the tools the
#          repo's own workflows need without a `nix shell` round-trip per call.
#
# Before this module the flake exposed no `devShells.default` at all: `nix
# develop` fell back to the ambient user PATH (jq/just/nixpkgs-fmt only), so
# shellcheck, shfmt, fd and unzip were missing. See
# docs/2026-12-09-efficiency-audit.md (F5) and EFFICIENCY-PROPOSALS.md
# 2026-09-29 / 2026-10-03.
#
# Usage: nix develop
#        direnv allow   (the repo's .envrc is `use flake`)
# =============================================================================

{ ... }:
{
  perSystem = { pkgs, ... }: {
    devShells.default = pkgs.mkShell {
      packages = with pkgs; [
        # Nix + repo workflow
        nix
        git
        just
        nixpkgs-fmt
        # Shell tooling (the repo embeds bash in writeShellScriptBin /
        # writeShellApplication; `bash -n` bisection is the expensive path)
        shellcheck
        shfmt
        # Everyday agent-shell tools
        fd
        unzip
        ripgrep
        jq
        python3
        sqlite
        curl
        gh
        hyperfine
        nix-tree
        coreutils
        findutils
        gnugrep
        gawk
      ];

      shellHook = ''
        echo "nixos-config devshell: nix fmt | just --list | just proposals"
      '';
    };
  };
}
