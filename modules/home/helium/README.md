# Helium

Chromium-based browser (built on ungoogled-chromium) with no Google service
dependencies, bundled ad/tracker blocking, and a deliberately minimal UI.
Packaged from the prebuilt upstream `.deb` by the pinned `helium` flake input —
**this repo carries no version or hash**, so upgrades are a flake-input bump.

Two modules, by necessity:

| Layer | Module | Owns |
|---|---|---|
| User | `modules/home/helium` | `enable`, `package`, `flags`, `defaultBrowser`, `profileDir`, `initialPrefs`, `initialBookmarks`, `newTabShortcuts`, `theme`, `widevine` |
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
| `my.programs.helium.newTabShortcuts` | `[]` | New-tab shortcuts seeded into a fresh profile |
| `my.programs.helium.theme.enable` | `true` | Generate the new-tab wallpaper from the system palette |
| `my.programs.helium.theme.overrides` | `{}` | Per-app colour overrides (roles/slots) for the wallpaper |
| `my.programs.helium.widevine.enable` | `false` | Link the Widevine CDM into the profile for DRM playback (Spotify Web, Netflix) |
| `my.programs.helium.widevine.package` | `pkgs.widevine-cdm` | CDM package (unfree) |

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
  widevine.enable = true;                         # Spotify Web / Netflix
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
    profile.name = "Sean Cairns";  # avatar-menu profile display name
    helium.browser = {
      layout = 1;                  # 0 classic / 1 compact / 2 vertical / 3 dynamic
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

- `profile.name` seeds the profile display name shown in the avatar menu; it is
  adopted into `Local State.profile.info_cache` on first run (verified against
  Helium 0.22.7.1). The workstation profile sets it to `flake.config.me.fullname`.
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

## Widevine (Spotify Web, Netflix)

Helium does not ship the Widevine CDM, so EME sites cannot play from a stock
profile. Enabling `my.programs.helium.widevine.enable`:

- symlinks `${pkgs.widevine-cdm}/share/google/chrome/WidevineCdm` into
  `${profileDir}/WidevineCdm/<version>`, and
- writes `latest-component-updated-widevine-cdm` with
  `{"Path":"<profileDir>/WidevineCdm/<version>"}`,

which is the hint file Chromium reads at startup. Restart Helium after the first
activation; `chrome://media-internals` / `helium://policy` are not involved, and
EME is not a policy. The package is unfree; the repo sets
`nixpkgs.config.allowUnfree = true`.

The workstation profile enables this already (`my.programs.helium.widevine.enable
= true`). ClearKey stays unsupported, which is fine — Spotify needs Widevine.

Do not judge support from a headless or `file://` probe: Helium and nixpkgs
Chromium both report `NotSupportedError` there even when headful playback works.
See GOTCHAS.md.

## New-tab background and shortcuts

`theme.nix` generates the new-tab wallpaper from the system theme: it writes a
solid 2x2 PNG in the resolved palette's `background` role to
`<profileDir>/Default/background.jpg` on **every** activation, and seeds
`ntp.custom_background_local_to_device = true` into a fresh profile. Switching
`my.theming.scheme` (or setting `my.programs.helium.theme.overrides`) therefore
restyles the new-tab page; there is no image to maintain in the repo.

The new-tab page paints its own opaque theme colour behind the image, so the
wallpaper cannot be transparent to the desktop — matching it to the palette
`background` is what keeps the page consistent with the rest of the theme. For
the desktop to show through, use a compositor opacity rule on the whole Helium
window instead.

The generated PNG is a read-only internal option
(`my.programs.helium.theme.backgroundImage`) and is content-sniffed, so the
`.jpg` name does not force JPEG. Set `theme.enable = false` to leave the
wallpaper to the user (Customize Chrome then owns it again).

`newTabShortcuts` seeds `custom_links.list` together with
`ntp.custom_links_visible` and `ntp.shortcuts_auto_removal_disabled` into a fresh
profile. These are personal data: never put a token-bearing URL in the repo (an
`opencode.ai/console/wrk_…` link is the example to avoid). An existing profile
keeps its own shortcut list.

The workstation profile sets the four non-sensitive shortcuts (YouTube, GitHub,
Wattpad, Spotify); the live opencode console shortcut is deliberately not copied
because its URL carries a `wrk_` token. `initialPrefs` also seeds the live
profile's Gmail `mailto` handler and light colour theme
(`user_color_theme_id`); the Stylix `BrowserThemeColor` policy may take
precedence over the latter.

## Appearance (UI-only) and extensions

Settings with no policy equivalent stay in `helium://settings → Appearance`
unless seeded with `initialPrefs` above: `helium.browser.layout` (`0` classic /
`1` compact / `2` vertical / `3` dynamic), `zen_mode`, `zen_mode_*_pinned`, `ui_density`,
`minimal_location_bar`, `centered_location_bar`, `rounded_frame`, `show_*`
buttons, `mru_tab_cycling`.

Extensions: the working channel is the system policy
`my.programs.helium.pinnedExtensions` (a CRX pinned in the store, force-installed
from a local `file://` manifest, applies to every profile and keeps the store
extension ID). `my.programs.helium.extensions` (Web Store IDs) does **not**
install in Helium — its updater omits `prodversion` and the store answers
`noupdate`; see `modules/nixos/helium/README.md`.

## Writing your own extension (in this repo)

Helium has no plugin API of its own — a "plugin" is a Chromium MV3 extension
(plus the standard `chrome.userScripts` API for injecting scripts). Since an
extension is just static files, it can be built by Nix and loaded unpacked from
the store:

```nix
# my.programs.helium.flags (per user, from this module)
flags = [
  "--load-extension=${pkgs.runCommand "my-ext" { } ''
    mkdir -p $out
    cp ${./my-ext/manifest.json} $out/manifest.json
    cp ${./my-ext/background.js} $out/background.js
  ''}"
];
```

**Pin the extension ID with a `key` in `manifest.json`.** Without it Chromium
derives the ID from the directory path, so every rebuild (new `/nix/store` hash)
becomes a *different* extension and loses its storage/settings. With a `key`,
the ID is `sha256(SPKI DER)[:16]` mapped to `a-p` and stays put no matter where
the directory lives — verified against Helium 0.22.7.1: the same manifest loaded
from `/tmp/ext` and from a `/nix/store/…-my-ext` path produced the same ID.
Generate a keypair once with `chrome://extensions → Pack extension` (it writes
the `.pem`) and paste the public key's base64 SPKI into the manifest.

A native-messaging host (for OS integration — clipboard, a NixOS service, …) is
found by Helium in `~/.config/net.imput.helium/NativeMessagingHosts/` or
`/etc/chromium/native-messaging-hosts/`, and its `allowed_origins` must list
`chrome-extension://<the pinned ID>/`.

Iteration: develop in a writable directory and point `--load-extension` at it
(the flag takes a path, so a plain checkout works), then move it into Nix when
stable — the store path is read-only, so edits there need a rebuild plus a
browser restart. For distribution to other users, force-install a **signed**
CRX through `pinnedExtensions` instead (unpacked extensions load only from the
`flags` of the profile that started the browser).

## Upgrades (automatic)

`helium` is in `nixos-unified.primary-inputs`
(`modules/flake-parts/nixos-flake.nix`), so `nix run .#update` / `just update`
and the weekly `update-flake.yml` workflow bump the pin; the upstream flake's
daily CI rewrites its `version` + `sha256`. Build/run the pinned package with
`nix build .#helium` / `nix run .#helium`.

## Caveats

- **Widevine is opt-in.** The CDM is not shipped; `widevine.enable` links
  `pkgs.widevine-cdm` (unfree) into the profile. Without it, Spotify Web,
  Netflix and Prime Video won't play — use the Spotify desktop client or
  Firefox instead.
- **No sync service**; bookmarks/passwords stay local (1Password via extension).
- **No built-in password manager** (patched out upstream).
- Pre-1.0 upstream; a bad release surfaces as a normal flake-update PR.
