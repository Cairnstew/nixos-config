# Helium — system defaults

Chrome Enterprise policies and extension installation for the Helium browser.
Companion to `modules/home/helium` (which installs the browser and owns
`enable` / `package` / `flags` / `defaultBrowser`).

**Why the split:** Helium only reads policies from `/etc/chromium/policies/…`
(verified with `strace`: it opens `managed/` and `recommended/` and never any
path under `$XDG_CONFIG_HOME`), so policy configuration has to be a NixOS
module. `/etc/chromium` is Chromium's own compiled-in policy directory, so
these files also apply to any other Chromium-family browser on the host.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `my.programs.helium.policies` | `{}` | Locked policies → `/etc/chromium/policies/managed/helium.json` |
| `my.programs.helium.recommendedPolicies` | `{}` | Overridable defaults → `…/recommended/helium.json` |
| `my.programs.helium.extensions` | `[]` | Chrome Web Store IDs force-installed via `ExtensionSettings` |
| `my.programs.helium.homepage` | `null` | `HomepageLocation` + `ShowHomeButton` (recommended) |
| `my.programs.helium.defaultSearch` | `null` | `duckduckgo`/`startpage`/`brave`/`kagi`/`google`/`ecosia`/`qwant` |
| `my.programs.helium.bookmarksBar` | `null` | `BookmarkBarEnabled` (recommended) |

## Usage

Both GUI hosts (desktop, laptop) inherit this block from
`my.profiles.workstation` (`modules/nixos/profiles/system/workstation.nix`) —
that profile is the single owner of the Helium defaults; a host only sets its
own `my.programs.helium` entry to override them.

```nix
my.programs.helium = {
  defaultSearch = "duckduckgo";
  bookmarksBar = false;
  extensions = [ "aeblfdkhhhdcdjpifhhbdiojplfjncoa" ]; # 1Password
  policies."BrowserSignin" = 0;
};
```

## Checking it took effect

- `helium://policy` in the browser lists loaded policies and their source
  (`Platform policy` = these files). `helium://version` shows the profile path.
- The loader runs early: a `RestoreOnStartup`/`RestoreOnStartupURLs` policy
  changed the tabs of a fresh profile in testing, so startup-time policies are
  picked up before navigation.

## What is *not* configurable here

- **Helium's own UI settings** (`helium.browser.layout` = 0 classic / 1 compact
  / 2 vertical, `zen_mode`, `ui_density`, `centered_location_bar`, …) are normal
  profile prefs, not policies. Helium does not read
  `/etc/chromium/initial_preferences`, so they cannot be seeded for new
  profiles either — set them once in `helium://settings → Appearance`.
- **Password manager** is patched out upstream
  (`patches/helium/core/disable-password-manager.patch`); use the 1Password
  extension.
- **`URLBlocklist`** was not enforced in a DevTools-driven test — don't rely on
  it without checking in the UI.
