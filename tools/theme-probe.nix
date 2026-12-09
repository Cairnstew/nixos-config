# tools/theme-probe.nix — lib-only palette + contrast probe.
#
# `lib/color.nix` and `lib/theming.nix` take only `{ lib }` and touch nothing in
# the flake, yet every colour check used to go through a full
# `builtins.getFlake` evaluation (measured 33.6 s warm). This evaluates the
# pinned `<nixpkgs>` lib and the two lib files directly, so a palette/contrast
# question costs one small eval instead of a repo eval.
#
# Usage:
#   nix eval --impure --json --expr 'import ./tools/theme-probe.nix { }' | jq .
#   nix eval --impure --json --expr 'import ./tools/theme-probe.nix { }' | jq '."catppuccin-mocha"'
#
# `--impure` is required only for `<nixpkgs>` resolution; pass `lib` explicitly
# to keep it pure: `import ./tools/theme-probe.nix { lib = <pinned lib>; }`.
{ lib ? (import <nixpkgs> { }).lib }:
let
  theming = import ../lib/theming.nix { inherit lib; };
  schemes = import ../lib/schemes/default.nix;

  probe =
    name:
    let
      c = theming.mkColors { scheme = name; };
    in
    {
      inherit (c) name slug variant polarity isDark;
      background = c.background;
      foreground = c.foreground;
      accent = c.accent;
      error = c.error;
      # WCAG ratios: text on background and accent on background.
      contrastForeground = c.color.contrast c.foreground c.background;
      contrastAccent = c.color.contrast c.accent c.background;
    };
in
builtins.listToAttrs (
  map
    (name: {
      inherit name;
      value = probe name;
    })
    (builtins.attrNames schemes)
)
