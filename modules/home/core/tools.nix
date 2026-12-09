# modules/home/core/tools.nix
#
# Always-on developer CLI tools, on the user profile so a bare agent shell (which
# does not inherit an interactive devshell) can call them directly.
#
# Grounded in the repeated pattern recorded in EFFICIENCY-PROPOSALS.md
# (2026-09-29 "put poppler-utils/unzip/python3/ripgrep/fd on the user profile",
# 2026-10-03 "shellcheck + shfmt in the dev shell") and in the audit
# docs/2026-12-09-efficiency-audit.md: before this, `fd`, `unzip`, `shellcheck`,
# `shfmt`, `hyperfine` and `nix-tree` were absent from PATH, so sessions either
# re-derived a `/nix/store/...` path or paid a `nix shell` round-trip.
{ pkgs, ... }:
{
  home.packages = with pkgs; [
    fd # fast file search (the Grep/Glob tools cover content, fd covers paths)
    unzip # avoids `python3 -m zipfile` / store-path hunting
    shellcheck # `bash -n` bisection cost ~15 calls in one measured session
    shfmt # shell formatting for the repo's embedded scripts
    hyperfine # benchmark a command instead of hand-rolling `time` loops
    nix-tree # inspect closure sizes before a long build / GC decision
  ];
}
