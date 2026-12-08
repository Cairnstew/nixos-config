# =============================================================================
# helium.nix — Helium browser package export
# =============================================================================
# Purpose: Surfaces the pinned Helium package so it can be exercised without
#          rebuilding a host: `nix build .#helium`, `nix run .#helium`.
#
# Inputs:
#   - inputs.helium — github:oxcl/nix-flake-helium-browser (version + hash are
#     maintained by that flake's CI; this repo only moves the pin)
#
# Outputs: perSystem.packages.helium — x86_64-linux / aarch64-linux only
# =============================================================================

{ inputs, lib, ... }:
{
  perSystem = { system, ... }: {
    packages = lib.optionalAttrs (builtins.hasAttr system inputs.helium.packages) {
      helium = inputs.helium.packages.${system}.helium;
    };
  };
}
