# Helium

Chromium-based browser (built on ungoogled-chromium) with no Google service
dependencies, bundled ad/tracker blocking, and a deliberately minimal UI.
Packaged from the prebuilt upstream `.deb` by the pinned `helium` flake input —
**this repo carries no version or hash**, so upgrades are a flake-input bump.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `my.programs.helium.enable` | `false` | Install Helium |
| `my.programs.helium.package` | `flake.inputs.helium.packages.${system}.helium` | Package to install |
| `my.programs.helium.flags` | `[]` | Flags baked into the wrapper |
| `my.programs.helium.policies` | `{}` | Chrome Enterprise policies → `~/.config/helium/policies/managed/nixos.json` |
| `my.programs.helium.extensions` | `[]` | Chrome Web Store IDs force-installed via `ExtensionSettings` |
| `my.programs.helium.defaultBrowser` | `false` | Handle `http(s)`/HTML (mkForce over `my.system.userDefaults`) |

## Usage

```nix
my.programs.helium = {
  enable = true;
  flags = [ "--enable-features=TouchpadOverscrollHistoryNavigation" ];
  extensions = [ "aeblfdkhhhdcdjpifhhbdiojplfjncoa" ]; # 1Password
};
```

## Upgrades (automatic)

`helium` is in `nixos-unified.primary-inputs`
(`modules/flake-parts/nixos-flake.nix`), so:

- `nix run .#update` / `just update` bumps the pin, and
- `.github/workflows/update-flake.yml` does the same weekly (PR + CI).

The upstream flake's own daily CI rewrites `version` + `sha256` in its
`helium.nix` whenever imputnet publishes a release, so the only moving part
here is `flake.lock`. Build/run the pinned package directly with
`nix build .#helium` or `nix run .#helium`.

## Caveats

- **No Widevine DRM** — Netflix, Spotify Web, Prime Video and similar will not
  play. Keep Firefox for those.
- **No sync service** (Helium ships no account/sync backend); bookmarks and
  passwords stay local unless 1Password/other extensions provide them.
- Still pre-1.0 upstream. Prefer `package = flake.inputs.helium.packages.…`
  (the default) over hand-built derivations so updates keep flowing.
- Chromium policy support lives at the *user* level here
  (`~/.config/helium/policies/…`); Chromium-family browsers read system
  policies more reliably, so for security-critical policies use a NixOS module
  instead.
