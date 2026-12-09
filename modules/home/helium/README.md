# Helium

Chromium-based browser (built on ungoogled-chromium) with no Google service
dependencies, bundled ad/tracker blocking, and a deliberately minimal UI.
Packaged from the prebuilt upstream `.deb` by the pinned `helium` flake input —
**this repo carries no version or hash**, so upgrades are a flake-input bump.

Two modules, by necessity:

| Layer | Module | Owns |
|---|---|---|
| User | `modules/home/helium` | `enable`, `package`, `flags`, `defaultBrowser` |
| System | `modules/nixos/helium` | `policies`, `recommendedPolicies`, `extensions`, `homepage`, `defaultSearch`, `bookmarksBar` |

## Options (home)

| Option | Default | Description |
|--------|---------|-------------|
| `my.programs.helium.enable` | `false` | Install Helium |
| `my.programs.helium.package` | `flake.inputs.helium.packages.${system}.helium` | Package to install |
| `my.programs.helium.flags` | `[]` | Flags baked into the wrapper |
| `my.programs.helium.defaultBrowser` | `false` | Handle `http(s)`/HTML (mkForce over `my.system.userDefaults`) |

Policies and extensions are declared on the **system** side — see
`modules/nixos/helium/README.md`; Helium ignores user-level policy files.

## Usage

```nix
# system
my.programs.helium = {
  defaultSearch = "duckduckgo";
  bookmarksBar = false;
  extensions = [ "aeblfdkhhhdcdjpifhhbdiojplfjncoa" ]; # 1Password
};

# home
my.programs.helium = {
  enable = true;
  flags = [ "--password-store=gnome-libsecret" ]; # desktop keyring
};
```

Both GUI hosts get this block from `my.profiles.workstation`
(`modules/nixos/profiles/system/workstation.nix`), which owns the shared
`bookmarksBar` / `extensions` policies and the per-user `enable` + `flags`.
A host only needs its own `my.programs.helium` entry to override those.

## Appearance (UI-only)

Helium's own settings are profile prefs, not policies, and it does not read
`/etc/chromium/initial_preferences`, so they cannot be seeded declaratively.
Set them once in `helium://settings → Appearance`:

`helium.browser.layout` (`0` classic / `1` compact / `2` vertical), `zen_mode`,
`zen_mode_*_pinned`, `ui_density`, `minimal_location_bar`,
`centered_location_bar`, `rounded_frame`, `show_*` buttons, `mru_tab_cycling`.

## Upgrades (automatic)

`helium` is in `nixos-unified.primary-inputs`
(`modules/flake-parts/nixos-flake.nix`), so `nix run .#update` / `just update`
and the weekly `update-flake.yml` workflow bump the pin; the upstream flake's
daily CI rewrites its `version` + `sha256`. Build/run the pinned package with
`nix build .#helium` / `nix run .#helium`.

## Caveats

- **No Widevine DRM** — Netflix, Spotify Web, Prime Video won't play. Keep
  Firefox for those.
- **No sync service**; bookmarks/passwords stay local (1Password via extension).
- **No built-in password manager** (patched out upstream).
- Pre-1.0 upstream; a bad release surfaces as a normal flake-update PR.
