# Helium

Chromium-based browser (built on ungoogled-chromium) with no Google service
dependencies, bundled ad/tracker blocking, and a deliberately minimal UI.
Packaged from the prebuilt upstream `.deb` by the pinned `helium` flake input —
**this repo carries no version or hash**, so upgrades are a flake-input bump.

Two modules, by necessity:

| Layer | Module | Owns |
|---|---|---|
| User | `modules/home/helium` | `enable`, `package`, `flags`, `defaultBrowser`, `profileDir`, `initialPrefs`, `initialBookmarks` |
| System | `modules/nixos/helium` | `policies`, `recommendedPolicies`, `extensions`, `homepage`, `defaultSearch`, `bookmarksBar`, `bookmarks`, `bookmarksFolder` |

## Options (home)

| Option | Default | Description |
|--------|---------|-------------|
| `my.programs.helium.enable` | `false` | Install Helium |
| `my.programs.helium.package` | `flake.inputs.helium.packages.${system}.helium` | Package to install |
| `my.programs.helium.flags` | `[]` | Flags baked into the wrapper |
| `my.programs.helium.defaultBrowser` | `false` | Handle `http(s)`/HTML (mkForce over `my.system.userDefaults`) |
| `my.programs.helium.profileDir` | `${config.xdg.configHome}/net.imput.helium` | User-data directory the seeds write into |
| `my.programs.helium.initialPrefs` | `{}` | Chromium prefs seeded into `Default/Preferences` (fresh profile only) |
| `my.programs.helium.initialBookmarks` | `[]` | Bookmarks seeded into the bookmarks bar (fresh profile only) |

Policies, extensions and the read-only managed bookmark folder are declared on
the **system** side — see `modules/nixos/helium/README.md`; Helium ignores
user-level policy files.

## Usage

```nix
# system
my.programs.helium = {
  defaultSearch = "duckduckgo";
  bookmarksBar = false;
  extensions = [ "aeblfdkhhhdcdjpifhhbdiojplfjncoa" ]; # 1Password
  bookmarks = [ { name = "NixOS"; url = "https://nixos.org/"; } ];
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

## Per-user settings: the profile seed

Helium reads **no** user-level policy file and does **not** read
`/etc/chromium/initial_preferences`, so a NixOS module cannot reach Helium's own
settings. The only per-user channel is the profile directory itself, and this
module uses it exactly once:

```nix
my.programs.helium = {
  initialPrefs = {
    helium.browser = {
      layout = 1;                  # 0 classic / 1 compact / 2 vertical
      zen_mode = true;
      centered_location_bar = false;
      minimal_location_bar = true;
    };
    bookmark_bar.show_on_all_tabs = true;
  };
  initialBookmarks = [
    { name = "NixOS"; url = "https://nixos.org/"; }
  ];
};
```

- The activation script writes `Default/Preferences` and/or
  `Default/Bookmarks` **only when the file does not exist** (a fresh user, or a
  wiped `profileDir`). Chromium owns both files afterwards: editing these
  options later does not change a live profile, and the browser overwrites its
  in-memory values when it exits.
- To re-seed, move the profile aside (`mv ~/.config/net.imput.helium{,.bak}`)
  and re-run `home-manager switch` — everything else in the profile goes with
  it.
- Read the current values out of a live profile with
  `jq .helium.browser ~/.config/net.imput.helium/Default/Preferences`, then copy
  the ones worth keeping into `initialPrefs`.

Verified against Helium 0.22.7.1 (Chromium 158): seeded prefs are adopted at
runtime (a seeded `intl.selected_languages = "fr-FR,fr"` shows up as
`navigator.language`), seeded bookmarks load into the bookmarks bar, and
Chromium does not verify the `Bookmarks` checksum on read.

## Appearance (UI-only) and extensions

Settings with no policy equivalent stay in `helium://settings → Appearance`
unless seeded with `initialPrefs` above: `helium.browser.layout` (`0` classic /
`1` compact / `2` vertical), `zen_mode`, `zen_mode_*_pinned`, `ui_density`,
`minimal_location_bar`, `centered_location_bar`, `rounded_frame`, `show_*`
buttons, `mru_tab_cycling`.

Extensions: the working channel is the system policy
`my.programs.helium.pinnedExtensions` (a CRX pinned in the store, force-installed
from a local `file://` manifest, applies to every profile and keeps the store
extension ID). `my.programs.helium.extensions` (Web Store IDs) does **not**
install in Helium — its updater omits `prodversion` and the store answers
`noupdate`; see `modules/nixos/helium/README.md`.
`--load-extension=<dir>` also works and can be passed through `flags` for a
per-user unpacked extension — but the extension ID is derived from the path, so
point it at a stable symlink (not a `/nix/store` path) or the ID changes on
every rebuild.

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
