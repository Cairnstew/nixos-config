# Task Heatmap

Quick reference for common maintenance tasks.Lists files to read and edit in order.

---

## Add a new NixOS host

**Read:**
1. `AGENTS.md` (§3.1 Quick Start, §6 Configuration Conventions)
2. `configurations/nixos/laptop/default.nix` (reference implementation)
3. `modules/nixos/common.nix` (to understand what's imported)

**Edit:**
1. `configurations/nixos/<hostname>/default.nix` (create new)
2. `configurations/nixos/<hostname>/hardware-configuration.nix` (create new, generate with `nixos-generate-config`)

---

## Add a new nix-darwin host

**Read:**
1. `AGENTS.md` (§3.1, check darwin is mentioned)
2. `flake.nix` (see available inputs and systems)

**Edit:**
1. `configurations/darwin/<hostname>.nix` (create new)

---



## Create a new my.* NixOS module

**Read:**
1. `modules/AGENT.md` (full module structure specification)
2. `modules/nixos/helium/` (small complete module: options, config, meta, tests, README)
3. `modules/nixos/docker/default.nix` (complete directory example)
4. `modules/nixos/docker/options.nix` (option declaration patterns)
5. `modules/nixos/docker/meta.nix` (metadata schema)

**Edit:**
1. `modules/nixos/<name>/default.nix` (create - import manifest only)
2. `modules/nixos/<name>/options.nix` (create - declare `my.*` options)
3. `modules/nixos/<name>/config.nix` (create - implementation)
4. `modules/nixos/<name>/meta.nix` (create - machine-readable contract)
5. `modules/nixos/<name>/tests.nix` (create - L0 assertions minimum)
6. `modules/nixos/<name>/README.md` (create - human documentation)

---

## Enable an existing profile for a host

**Read:**
1. `configurations/nixos/laptop/default.nix` (see how profiles are enabled)
2. `modules/nixos/profiles/system/default.nix` (available system profiles)
3. `modules/nixos/profiles/home/default.nix` (available home profiles)

**Edit:**
1. `configurations/nixos/<hostname>/default.nix` (add `my.profiles.<name>.enable = true;` or `my.homeProfiles.<name>.enable = true;`)

---

## Add a new package to packages/

**Read:**
1. `modules/flake-parts/packages.nix` (see how packages are exported)
2. `packages/nix-template-selector.nix` (single-file package example)
3. `packages/xmltv/default.nix` (directory package example)

**Edit:**
1. `packages/<name>.nix` (create new, or `packages/<name>/default.nix` for complex packages)

---

## Add a new overlay

**Read:**
1. `overlays/default.nix` (see current overlays)

**Edit:**
1. `overlays/default.nix` (add overlay function to the attrset)

---

## Add a new Ventoy ISO (from a per-host config)

**Read:**
1. `AGENTS.md` (§2 Directory → Flake Output Map)
2. `modules/flake-parts/ventoy/README.md` (full ventoy system docs)
3. `modules/nixos/ventoy/default.nix` (current host ISO options)

**Edit:**
1. `configurations/nixos/<hostname>/default.nix` (add `my.ventoy.enable = true` and `my.ventoy.isos.<name> = { source = ...; target = "..."; }`)
2. Rebuild + redeploy: `just ventoy-deploy`

---

## Build and deploy the NixOS installer ISO

**Read:**
1. `modules/flake-parts/ventoy/README.md` (workflow section)
2. `modules/flake-parts/live-iso/` (live-iso builder — ISO is `live.isos.ventoy` in `ventoy/config.nix`)

**Edit:**
1. `sudo just ventoy-iso` — build the deploy ISO (requires `--impure` for agenix secrets)
2. `just ventoy-deploy` — deploy to USB
3. Verify: `sha256sum <store-iso> <usb-iso>` — hashes must match

---

## Debug a Ventoy boot failure

**Read:**
1. `modules/flake-parts/ventoy/README.md` (debugging section)
2. `GOTCHAS.md` (installer ISO corruption entry)

**Diagnostic steps:**
1. Check if ISO is corrupt: `sha256sum <store-iso> <usb-iso>`
2. Check disk space: `df -h /run/media/*/VENTOY`
3. Check deploy state: `cat /run/media/*/VENTOY/ventoy/.deploy-state`
4. Check USB for partial files: `ls -lah /run/media/*/VENTOY/iso/linux/`
5. Re-deploy: `rm /run/media/*/VENTOY/iso/linux/nixos-installer*.iso && just ventoy-deploy`
6. Verify integrity passes before rebooting

---

## Add a new agenix secret and wire it to a module

**Read:**
1. `modules/nixos/secrets/secrets-manifest.json` (existing secret declarations)
2. Target module that will consume the secret (e.g., `modules/nixos/gitreposync/options.nix`)

**Edit:**
1. `modules/nixos/common.nix` (add new host key if needed to `agenixManager.keys.systems`)
2. `modules/nixos/secrets/secrets-manifest.json` (add entry: `{"name": "<name>", "scope": "all", "owner": "root"}`)
3. Create `modules/nixos/secrets/<name>.age` (encrypt with `agenix-manager new` or `agenix -e modules/nixos/secrets/<name>.age`)
4. Target module `options.nix` (add `secretPath` or similar option if needed)
5. Target module `config.nix` (wire `config.age.secrets.<name>.path` to service)
6. Add ownership override if needed: `age.secrets.<name>.owner = lib.mkForce "user";` in the consumer module

---

## Add or update a music playlist (hash-pinned downloads)

**Read:**
1. `modules/nixos/music/README.md` (options + adding/updating walkthrough)
2. `modules/nixos/music/playlist-builder.nix` (the shared "hashify" builder)
3. `modules/flake-parts/music.nix` (auto-wired packages/apps)

**Edit:**
1. `modules/nixos/music/playlists/<name>/songs.toml` (declaration: `name`, `source` = `direct`/`yt-dlp`, `[[songs]]`)
2. `git add` songs.toml first (flake snapshots only see tracked files), then `nix run .#music-checksums-<name>` → commit `checksums.json`
3. Host config: `my.services.music.enable = true; my.services.music.playlists.<name>.enable = true;`

---

## Change the system colour scheme

**Read:**
1. `lib/README.md` (the palette, the role mapping, the override rules)
2. `modules/nixos/theming/README.md` (what modules read)

**Edit:**
1. `config.nix` → `theming.scheme = "<slug>";` (list them with
   `nix eval --json .#lib.theming.schemeNames`)
2. Optional per-colour tweaks in the same file → `theming.overrides`

**Add a new scheme instead of overriding:** drop one file into `lib/schemes/`
containing `polarity` and `base00`–`base0F`. Nothing else needs editing — the
catalog is auto-discovered and the module tests will validate it.

**Read colours from a module:** `config.my.theming.colors.<role>`
(NixOS and Home Manager are identical), or `config.my.theming.lib.color.*`
for contrast/mix/alpha maths.

---

# Option Registry

All `my.*` options declared across module files. This registry is curated for
day-to-day use — each module's `options.nix` remains the exhaustive source.

## my.profiles.* (System Profiles)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.profiles.workstation.enable` | bool | `false` | Workstation profile (desktop/laptop) |
| `my.profiles.server.enable` | bool | `false` | Server profile (headless) |
| `my.profiles.minimal.enable` | bool | `false` | Minimal profile (bare essentials) |
| `my.profiles.gaming.enable` | bool | `false` | Gaming profile (Steam, games, etc.) |
| `my.profiles.gaming.minecraftServers` | list[str] | `[]` | Minecraft servers to enable (names from `my.services.minecraftServer.servers`, defined in `modules/nixos/minecraft-server/servers/`) |
| `my.profiles.media.enable` | bool | `false` | Media stack (Prowlarr, Sonarr, Radarr, Jellyfin) |
| `my.profiles.entertainment.enable` | bool | `false` | Entertainment bundle (gaming, music, media services) |
| `my.profiles.development.enable` | bool | `false` | Development profile (dev tools, containers) — enabled by `mkDefault` in `common.nix` |
| `my.profiles.ai.enable` | bool | `false` | AI frontend services (RisuAI, Open WebUI, Letta, Jan) |
| `my.profiles.desktop.choice` | null/enum | `null` | Desktop-environment selection: `"hyprland"`, `"gnome"`, or `null` |
| `my.profiles.desktop.hyprland.enable` | bool | `false` | Hyprland Wayland compositor |
| `my.profiles.desktop.gnome.enable` | bool | `false` | GNOME desktop environment |
| `my.profiles.gpu.mesa.enable` | bool | `false` | Mesa GPU drivers (Intel/AMD) |
| `my.profiles.gpu.nvidia.enable` | bool | `false` | NVIDIA GPU drivers (full desktop) |
| `my.profiles.gpu.nvidia-headless.enable` | bool | `false` | NVIDIA GPU drivers (headless/CUDA) |
| `my.profiles.testing.enable` | bool | `false` | Module smoke tests and health checks (`my.testing`) |
| `my.profiles.location.enable` | bool | `false` | Location services (timezone, geoclue) |
| `my.profiles.battery.enable` | bool | `false` | Battery/power management |
| `my.profiles.power.desktop.enable` | bool | `false` | Desktop power profile (never sleep, no lock) |
| `my.profiles.power.laptop.enable` | bool | `false` | Laptop power profile (battery-aware, lock on idle) |
| `my.profiles.theming.stylix.enable` | bool | `false` | Stylix theming framework |

## my.homeProfiles.* (Home Profiles)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.homeProfiles.common.enable` | bool | `false` | Common home profile (shell, basic tools) |
| `my.homeProfiles.desktop.enable` | bool | `false` | Desktop home profile (GUI apps) |
| `my.homeProfiles.development.enable` | bool | `false` | Development home profile (dev tools) |
| `my.homeProfiles.minimal.enable` | bool | `false` | Minimal home profile (essential only) |
| `my.homeProfiles.server.enable` | bool | `false` | Server home profile (SSH tools) |

## my.programs.* (User Programs)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.programs.spotify.enable` | bool | `false` | Spotify music client |
| `my.programs.ventoy.enable` | bool | `false` | Ventoy bootable USB creator |
| `my.ventoy.enable` | bool | `false` | Contribute ISOs to Ventoy USB |
| `my.ventoy.isos` | attrs | `{}` | ISOs this host contributes to Ventoy USB |
| `my.ventoy.hostIso.enable` | bool | `false` | Build this host's NixOS ISO and add to Ventoy (deprecated — use ventoy.installerIso) |
| `my.programs.uup-converter.enable` | bool | `false` | Windows ISO conversion tool |
| `my.programs.whatsapp-electron.enable` | bool | `false` | WhatsApp Electron client |
| `my.programs.udiskie.enable` | bool | `false` | Udiskie automount daemon |
| `my.programs.ghostty.enable` | bool | `false` | Ghostty terminal emulator |
| `my.programs.ghostty.enableSystemd` | bool | `true` | Enable systemd service for Ghostty |
| `my.programs.ghostty.package` | package | `pkgs.ghostty` | Ghostty package to use |
| `my.programs.ghostty.fontSize` | int | `12` | Font size |
| `my.programs.ghostty.windowWidth` | int | `100` | Window width in columns |
| `my.programs.ghostty.windowHeight` | int | `30` | Window height in rows |
| `my.programs.ghostty.theme` | str | `"catppuccin-mocha"` | Color theme |
| `my.programs.ghostty.gtkTitlebar` | bool | `false` | Use GTK titlebar |
| `my.programs.ghostty.clearDefaultKeybinds` | bool | `true` | Clear default keybindings |
| `my.programs.ghostty.keybindings` | attrs | `{}` | Keybinding configuration |
| `my.programs.gh.enable` | bool | `false` | GitHub CLI |
| `my.programs.just.enable` | bool | `false` | Just command runner |
| `my.programs.vscode.enable` | bool | `false` | VSCode editor |
| `my.programs.zsh.enable` | bool | `false` | Zsh shell |
| `my.programs.bash.enable` | bool | `false` | Bash shell |
| `my.programs.localsend.enable` | bool | `false` | LocalSend file sharing |
| `my.programs.discord.enable` | bool | `false` | Discord client |
| `my.programs.discord.tui.enable` | bool | `false` | Use Endcord TUI client |
| `my.programs.discord.tui.profile.<name>.enable` | bool | `false` | Enable this Endcord profile |
| `my.programs.discord.tui.profile.<name>.tokenFile` | nullOr path | `null` | Token file for Endcord autoconnect |
| `my.programs.aider.enable` | bool | `false` | Aider AI coding assistant |
| `my.programs.cudatext.enable` | bool | `false` | CudaText editor |
| `my.programs.freecad.enable` | bool | `false` | FreeCAD CAD software |
| `my.programs.thunderbird.enable` | bool | `false` | Thunderbird email client |
| `my.programs.thunderbird.email` | str | — | Email address |
| `my.programs.thunderbird.username` | str | — | Username for email |
| `my.programs.obsidian.enable` | bool | `false` | Obsidian note-taking |
| `my.programs.obs-studio.enable` | bool | `false` | OBS Studio recording/streaming |
| `my.programs.obs-studio.package` | package | `pkgs.obs-studio` | OBS Studio package |
| `my.programs.obs-studio.plugins` | list of package | `[]` | OBS plugins wrapped into the package |
| `my.programs.obs-studio.recordingPath` | nullOr str | `null` | Recording output directory written into OBS profiles |
| `my.programs.losslesscut.enable` | bool | `false` | LosslessCut lossless clip trim/merge editor |
| `my.programs.losslesscut.package` | package | `pkgs.losslesscut-bin` | LosslessCut package |
| `my.programs.shotcut.enable` | bool | `false` | Shotcut non-linear video editor |
| `my.programs.shotcut.package` | package | `pkgs.shotcut` | Shotcut package |
| `my.programs.direnv.enable` | bool | `false` | direnv with nix-direnv |
| `my.programs.firefox.enable` | bool | `false` | Firefox browser |
| `my.programs.helium.enable` | bool | `false` | Helium browser (Chromium/ungoogled; package pinned by the auto-bumped `helium` flake input) |
| `my.programs.helium.flags` | list[str] | `[]` | Command-line flags baked into the Helium wrapper |
| `my.programs.helium.remoteDebugging.enable` | bool | `false` | Add `--remote-debugging-port` so DevTools/MCP can control the live browser |
| `my.programs.helium.remoteDebugging.port` | port | `0` | Fixed CDP port; `0` = ephemeral, discovered from `DevToolsActivePort` |
| `my.programs.helium.policies` | attrs | `{}` | Locked Chrome Enterprise policies → `/etc/chromium/policies/managed/helium.json` |
| `my.programs.helium.recommendedPolicies` | attrs | `{}` | Overridable policy defaults → `/etc/chromium/policies/recommended/helium.json` |
| `my.programs.helium.extensions` | list[str] | `[]` | Chrome Web Store IDs force-installed via `ExtensionSettings` (no-op in Helium) |
| `my.programs.helium.pinnedExtensions` | list of package | `[]` | CRX packages with `id`/`version` passthru, force-installed from the store via a local `file://` manifest |
| `my.programs.helium.homepage` | nullOr str | `null` | `HomepageLocation` + `HomepageIsNewTabPage = false` + `ShowHomeButton` |
| `my.programs.helium.defaultSearch` | nullOr enum | `null` | Recommended `DefaultSearchProvider*` (duckduckgo/startpage/brave/kagi/google/ecosia/qwant) |
| `my.programs.helium.bookmarksBar` | nullOr bool | `null` | `BookmarkBarEnabled` |
| `my.programs.helium.bookmarks` | list of {name,url,children} | `[]` | Read-only `ManagedBookmarks` folder, present in every profile (incl. existing ones) |
| `my.programs.helium.bookmarksFolder` | str | `"Managed bookmarks"` | `toplevel_name` of the managed folder |
| `my.programs.helium.profileDir` | str | `''${config.xdg.configHome}/net.imput.helium` | Profile dir the per-user seeds write into |
| `my.programs.helium.initialPrefs` | attrs | `{}` | Chromium prefs seeded into `Default/Preferences` — fresh profile only |
| `my.programs.helium.initialBookmarks` | list of {name,url,children} | `[]` | Editable bookmarks seeded into the bar — fresh profile only |
| `my.programs.helium.applyToExistingProfile` | bool | `false` | Merge the prefs into an existing profile on every activation (config wins; skipped while Helium runs; shortcuts union by URL) |
| `my.programs.helium.theme.enable` | bool | `true` | Generate the new-tab wallpaper from the resolved palette's background role |
| `my.programs.helium.theme.overrides` | attrs | `{}` | Per-app colour overrides used to derive the wallpaper colour |
| `my.programs.helium.newTabShortcuts` | list of {title,url} | `[]` | New-tab shortcuts seeded into a fresh profile |
| `my.programs.helium.widevine.enable` | bool | `false` | Link the unfree Widevine CDM into the profile so DRM sites (Spotify Web, Netflix) play |
| `my.programs.helium.widevine.package` | package | `pkgs.widevine-cdm` | Widevine CDM package |
| `my.programs.helium.defaultBrowser` | bool | `false` | Make Helium the http(s)/HTML handler (mkForce over `my.system.userDefaults`) |
| `my.programs.qutebrowser.enable` | bool | `false` | qutebrowser with 1Password userscript + Google sign-in UA fix |
| `my.programs.qutebrowser.onePassword.enable` | bool | `true` | Install/bind the 1Password `op` userscript |
| `my.programs.qutebrowser.onePassword.keybinding` | str | `<Ctrl-Shift-p>` | Key binding for the 1Password fill userscript |
| `my.programs.qutebrowser.googleSignInFix.enable` | bool | `true` | Pin a Firefox UA for Google identity endpoints |
| `my.programs.qutebrowser.googleSignInFix.userAgent` | str | Firefox 135 UA | UA used for accounts.google.com / accounts.youtube.com |
| `my.programs.youtube-music.enable` | bool | `false` | YouTube Music client |
| `my.programs.steam.enable` | bool | `false` | Steam gaming platform (32-bit, unfree, system-wide) |
| `my.programs.godot.enable` | bool | `false` | Godot game engine and development tools |
| `my.programs.godot.engine.enable` | bool | `true` | Install the Godot Engine editor |
| `my.programs.godot.engine.package` | null/pkg | `null` | Custom Godot package to use |
| `my.programs.godot.engine.headless.enable` | bool | `false` | Install Godot headless/server build |
| `my.programs.godot.exportTemplates.enable` | bool | `false` | Install Godot export templates |
| `my.programs.godot.exportTemplates.autoDownload` | bool | `false` | Auto-place templates in editor dir |
| `my.programs.godot.gdscript.enable` | bool | `false` | GDScript tooling (linter, formatter) |
| `my.programs.godot.mono.enable` | bool | `false` | Mono/C# support (requires dotnet-sdk) |
| `my.programs.godot.mcp.enable` | bool | `false` | Godot MCP server for AI assistance |
| `my.programs.godot.mcp.port` | port | `3101` | MCP server port |
| `my.programs.godot.mcp.openFirewall` | bool | `false` | Open MCP port in firewall |
| `my.programs.godot.pckTool.enable` | bool | `false` | godotpcktool for .pck files |
| `my.programs.godot.companionApps.enable` | bool | `false` | Companion game dev applications |
| `my.programs.godot.companionApps.aseprite` | bool | `false` | Aseprite pixel art editor |
| `my.programs.godot.companionApps.blender` | bool | `false` | Blender 3D modelling |
| `my.programs.godot.companionApps.inkscape` | bool | `false` | Inkscape vector graphics |
| `my.programs.godot.companionApps.audacity` | bool | `false` | Audacity audio editor |
| `my.programs.godot.companionApps.pixelorama` | bool | `false` | Pixelorama sprite editor |
| `my.programs.godot.companionApps.tiled` | bool | `false` | Tiled tile map editor |
| `my.programs.godot.companionApps.texturePacker` | bool | `false` | TexturePacker sprite sheets |
| `my.programs.godot.editor.settingsFile` | null/path | `null` | Pre-populate editor settings file |
| `my.programs.godot.projects` | attrs | `{}` | Declared Godot projects with desktop entries |
| `my.programs.steam.remotePlay.openFirewall` | bool | `false` | Open firewall for Steam Remote Play Together |
| `my.programs.steam.dedicatedServer.openFirewall` | bool | `false` | Open firewall for Steam dedicated servers |
| `my.programs.steam.gamemode.enable` | bool | `false` | Enable Feral Gamemode |
| `my.programs.steam.extraCompatPaths` | str? | `null` | Extra Proton compatibility tool paths |
| `my.programs.hearthstone.enable` | bool | `false` | Native Hearthstone launcher |
| `my.programs.hearthstone.package` | null/pkg | `null` | Custom hearthstone-linux-gui package |
| `my.programs.hearthstone.dataDir` | null/path | `null` | Game data directory (e.g. /mnt/media/hearthstone) |
| `my.programs.riotGames.enable` | bool | `false` | LoL/TFT dual-boot launcher (no Wine path — Vanguard) |
| `my.programs.riotGames.leagueOfLegends.enable` | bool | `true` | Desktop entry: League (reboot to Windows) |
| `my.programs.riotGames.teamfightTactics.enable` | bool | `true` | Desktop entry: TFT (reboot to Windows) |
| `my.programs.riotGames.windows.bootEntry` | str | `"Windows 11"` | GRUB menu title of the Windows install |
| `my.programs.riotGames.mobileMirror.enable` | bool | `false` | scrcpy mirroring of the Android TFT client |
| `my.programs.riotGames.mobileMirror.maxSize` | int | `1920` | scrcpy `--max-size` |
| `my.programs.riotGames.mobileMirror.maxFps` | int | `60` | scrcpy `--max-fps` |
| `my.programs.riotGames.mobileMirror.extraArgs` | list | `[]` | Extra scrcpy arguments |
| `my.programs.riotGames.extraPackages` | list | `[]` | Extra system packages |
| `my.programs.lutris.enable` | bool | `false` | Lutris game manager |
| `my.programs.lutris.gamemode.enable` | bool | `true` | Feral Gamemode for Lutris |
| `my.programs.lutris.mangohud.enable` | bool | `false` | MangoHud overlay for Lutris |
| `my.programs.lutris.gamescope.enable` | bool | `false` | Gamescope micro-compositor |
| `my.programs.lutris.gamescope.openFirewall` | bool | `false` | Open ports for Gamescope streaming |
| `my.programs.lutris.battlenet.enable` | bool | `false` | Battle.net via Lutris + Wine WoW64 |
| `my.programs.lutris.battlenet.wine.package` | package | `wineWow64Packages.stable` | Wine package for Battle.net |
| `my.programs.lutris.battlenet.winetricks.enable` | bool | `true` | Install winetricks |
| `my.programs.lutris.battlenet.protonup.enable` | bool | `false` | Install protonup-ng for Wine-GE |
| `my.programs.lutris.battlenet.settings.esync` | bool | `true` | Eventfd synchronization |
| `my.programs.lutris.battlenet.settings.fsync` | bool | `true` | Futex synchronization |
| `my.programs.lutris.battlenet.settings.dxvk` | bool | `true` | DXVK for DirectX 9-11 |
| `my.programs.lutris.battlenet.settings.vkd3d` | bool | `true` | VKD3D for DirectX 12 |
| `my.programs.lutris.battlenet.settings.overrides` | attrs | `{"dwrite":"n"}` | WINEDLLOVERRIDES |
| `my.programs.lutris.battlenet.settings.env` | attrs | *(see options)* | Launch environment variables |
| `my.programs.lutris.battlenet.gamescope.enable` | bool | `false` | Wrap in Gamescope for Wayland fix |
| `my.programs.lutris.battlenet.gamescope.fullscreen` | bool | `true` | Gamescope fullscreen mode |
| `my.programs.lutris.battlenet.gamescope.width` | int | `0` | Gamescope internal width |
| `my.programs.lutris.battlenet.gamescope.height` | int | `0` | Gamescope internal height |
| `my.programs.lutris.battlenet.gamescope.windowWidth` | int | `1280` | Gamescope output width |
| `my.programs.lutris.battlenet.gamescope.windowHeight` | int | `720` | Gamescope output height |
| `my.programs.lutris.battlenet.gamescope.refreshRate` | int? | `null` | Refresh rate limit |
| `my.programs.lutris.battlenet.gamescope.extraArgs` | list | `[]` | Extra Gamescope arguments |
| `my.programs.lutris.extraPackages` | list | `[]` | Extra Lutris-related packages |
| `my.programs.minecraft.enable` | bool | `false` | Minecraft client launcher |
| `my.programs.minecraft.launcher` | enum | `"prismlauncher"` | Launcher (`prismlauncher`/`modrinth-app`) |
| `my.programs.minecraft.package` | null/pkg | `null` | Override the launcher package entirely |
| `my.programs.minecraft.jdks` | list | `[]` | Extra JDKs exposed to the launcher |
| `my.programs.minecraft.extraPackages` | list | `[]` | Extra Minecraft-related packages |
| `my.programs.minecraft.dataDir` | null/path | `null` | Prism Launcher data dir (e.g. /mnt/media/Modding/PrismLauncher) |
| `my.programs.minecraft.repo.url` | null/str | `null` | Git remote (e.g. GitHub) mirroring the data dir |
| `my.programs.minecraft.repo.branch` | null/str | `null` | Branch to check out after sync |
| `my.programs.minecraft.repo.interval` | str | `"15m"` | Sync interval |
| `my.programs.minecraft.repo.conflictStrategy` | enum | `"stash-and-pull"` | How to integrate remote changes |
| `my.programs.minecraft.repo.autoPush` | bool | `false` | Push local commits after syncing |
| `my.programs.minecraft.repo.agenix.enable` | bool | `false` | Inject GitHub token for private repos |
| `my.programs.minecraft.gamescope.enable` | bool | `false` | Wrap launcher in gamescope |
| `my.programs.minecraft.gamescope.package` | package | `pkgs.gamescope` | gamescope package |
| `my.programs.steam.extraPackages` | list | `[]` | Extra Steam-related packages |
| `my.programs.steam.hyprland.enable` | bool | `false` | Enable Hyprland window rules for Steam games |
| `my.programs.steam.hyprland.forceMonitor` | str? | `null` | Fallback monitor for all Steam games (e.g. DP-1) |
| `my.programs.steam.games.<name>.monitor` | str? | `null` | Per-game Hyprland monitor override |
| `my.programs.steam.games.<name>.windowClass` | str? | `null` | Hyprland window class (defaults to steam_app_&lt;appId&gt;) |
| `my.programs.steam.games.<name>.gamescope.enable` | bool | `false` | Wrap in Gamescope for proper fullscreen on Wayland |
| `my.programs.steam.games.<name>.gamescope.width` | int | `0` | Internal resolution width |
| `my.programs.steam.games.<name>.gamescope.height` | int | `0` | Internal resolution height |
| `my.programs.steam.games.<name>.gamescope.refreshRate` | int? | `null` | Refresh rate limit |
| `my.programs.steam.games.<name>.gamescope.fullscreen` | bool | `true` | Start in fullscreen mode |
| `my.programs.steam.games.<name>.gamescope.adaptiveSync` | bool | `false` | Adaptive sync / VRR |
| `my.programs.steam.games.<name>.gamescope.extraArgs` | list | `[]` | Extra gamescope arguments |
| `my.programs.rstudio.enable` | bool | `false` | RStudio IDE |
| `my.programs.vncviewer.enable` | bool | `false` | VNC viewer client (pairs with `my.services.remoteGui`) |
| `my.programs.vncviewer.package` | pkg | `pkgs.tigervnc` | VNC viewer package (provides `vncviewer`) |
| `my.programs.vncviewer.connections.<name>.host` | str | — | VNC server hostname/IP |
| `my.programs.vncviewer.connections.<name>.port` | port | `5900` | VNC server port |
| `my.programs.vncviewer.connections.<name>.passwordFile` | null/path | `null` | VNC password file (first line) |
| `my.programs.vncviewer.connections.<name>.viewOnly` | bool | `false` | No keyboard/mouse input |
| `my.programs.vncviewer.connections.<name>.fullscreen` | bool | `false` | Start fullscreen |
| `my.programs.vncviewer.connections.<name>.scale` | null/int | `null` | Scaling percentage (10–400) |
| `my.programs.vncviewer.connections.<name>.extraArgs` | list | `[]` | Extra `vncviewer` args |
| `my.programs.yazi.enable` | bool | `false` | Yazi terminal file manager |
| `my.programs.superfile.enable` | bool | `false` | superfile TUI file manager (SUPER+E target) |
| `my.programs.superfile.package` | pkg | `pkgs.superfile` | superfile package (binary is `superfile`, not `spf`) |
| `my.programs.superfile.settings` | attrs | `{}` | Extra `config.toml` keys, merged over module defaults |
| `my.programs.superfile.themes` | attrs | `{}` | Extra theme files → `superfile/theme/<name>.toml` |
| `my.programs.superfile.editor` | str | `""` | File editor (`e`); empty = `$EDITOR` then `nano` |
| `my.programs.superfile.dirEditor` | str | `preferences.editor` | Directory editor (`E`); upstream's `vi` is absent on NixOS |
| `my.programs.superfile.previews.pdf` | bool | `true` | Install `poppler-utils` for first-page PDF thumbnails |
| `my.programs.superfile.previews.video` | bool | `false` | Install `ffmpeg` for video thumbnails |
| `my.programs.superfile.extraPackages` | list | `[]` | Extra PATH packages |
| `my.programs._1password.enable` | bool | `true` | 1Password CLI + setgid wrapper |
| `my.programs._1password.gui.enable` | bool | `config.my.profiles.workstation.enable` | 1Password desktop app, polkit, SSH agent |
| `my.programs.ssh-1password.enable` | bool | `false` | 1Password SSH agent |

## my.services.* (System Services)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.services.game-servers.enable` | bool | `false` | Steam/generic dedicated game servers via steamcmd |
| `my.services.game-servers.user` | str | `"game-servers"` | Service user |
| `my.services.game-servers.group` | str | `"game-servers"` | Service group |
| `my.services.game-servers.dataDir` | str | `"/var/lib/game-servers"` | Base install dir |
| `my.services.game-servers.servers.<name>.appId` | str | — | Steam App ID of dedicated server |
| `my.services.game-servers.servers.<name>.startCommand` | str | — | Server binary relative to stateDir |
| `my.services.game-servers.servers.<name>.args` | list | `[]` | Extra server args |
| `my.services.game-servers.servers.<name>.autoUpdate` | bool | `false` | steamcmd update at start |
| `my.services.game-servers.servers.<name>.updateSchedule` | null/str | `null` | Optional update timer (e.g. `"daily"`) |
| `my.services.game-servers.servers.<name>.openFirewall` | bool | `false` | Open `ports` in firewall |
| `my.services.game-servers.servers.<name>.ports` | list | `[]` | `{ port, protocol }` list |
| `my.services.game-servers.servers.<name>.monitoring.enable` | bool | `false` | A2S exporter for this server |
| `my.services.game-servers.servers.<name>.monitoring.queryPort` | null/port | `null` | A2S query port (game port + 1) |
| `my.services.game-servers.monitoring.enable` | bool | `false` | Enable exporter units |
| `my.services.game-servers.monitoring.exporter` | null/package | self pkg | a2s-exporter package |
| `my.services.minecraftServer.enable` | bool | `false` | Declarative Minecraft servers (nix-minecraft) |
| `my.services.minecraftServer.eula` | bool | `false` | Accept Mojang's EULA (required) |
| `my.services.minecraftServer.opencode.enable` | bool | `true` | Add packwiz/modpack tools (CLI, checksums, status, config/patch, inspect, pin, update-safe), skill & command to opencode |
| `my.services.minecraftServer.dataDir` | path | `/mnt/data/minecraft` | Base data dir for all servers |
| `my.services.minecraftServer.packDir` | path | `/mnt/data/minecraft/packs` | Drop directory for modpack zips (scp here) |
| `my.services.minecraftServer.openFirewall` | bool | `false` | Open ports for all servers |
| `my.services.minecraftServer.managementSystem` | submodule | `{ systemdSocket.enable = true; }` | Console system (systemd-socket default / tmux) |
| `my.services.minecraftServer.web.enable` | bool | `false` | Per-server ttyd web consoles |
| `my.services.minecraftServer.web.portBase` | port | `7681` | First console port (base + sorted index) |
| `my.services.minecraftServer.web.bind` | str | `"127.0.0.1"` | Console bind address |
| `my.services.minecraftServer.web.user` | str | `"minecraft-web"` | Console user (in group `minecraft`) |
| `my.services.minecraftServer.web.username` / `.passwordFile` | null | `null` | Optional basic auth |
| `my.services.minecraftServer.web.proxyUpstream` | bool | `true` | Register consoles on proxy dashboard |
| `my.services.minecraftServer.servers.<name>.package` | pkg | — | Server package (e.g. neoforgeServers.neoforge-1_21_1-21_1_238) |
| `my.services.minecraftServer.servers.<name>.jvmOpts` | str | `"-Xmx4G -Xms2G"` | JVM flags |
| `my.services.minecraftServer.servers.<name>.port` | port | `25565` | Game port (merged into serverProperties) |
| `my.services.minecraftServer.servers.<name>.autoStart` | bool | `true` | Start at boot |
| `my.services.minecraftServer.servers.<name>.serverProperties` | attrs | `{}` | Declarative server.properties |
| `my.services.minecraftServer.servers.<name>.whitelist` | attrs | `{}` | Username → UUID map |
| `my.services.minecraftServer.servers.<name>.operators` | attrs | `{}` | Username → UUID map |
| `my.services.minecraftServer.servers.<name>.openFirewall` | bool | `false` | Open this server's ports |
| `my.services.minecraftServer.servers.<name>.packZip` | null/str | `null` | Modpack zip/mrpack in packDir to unpack at start |
| `my.services.minecraftServer.servers.<name>.restartOnZipChange` | bool | `true` | Auto-restart server when packZip changes |
| `my.services.minecraftServer.servers.<name>.packwiz` | null/path | `null` | Path to a packwiz modpack dir in this flake (mods built via packwiz2nix) |
| `my.services.minecraftServer.servers.<name>.pack` | null/str | `null` | Modpack content dir or fetchModrinthModpack derivation |
| `my.services.minecraftServer.servers.<name>.migrateFrom` | null/str | `null` | Copy world from old server-data dir on first start |
| `my.services.minecraftServer.servers.<name>.extraSymlinks` | attrs | `{}` | Extra path → data-dir symlinks |
| `my.services.minecraftServer.servers.<name>.restart` | str | `"on-failure"` | systemd Restart policy |
| `my.services.minecraftServer.servers.<name>.managementSystem` | submodule | `{ tmux.enable = true; }` | Console: tmux or systemd-socket |
| `my.services.tailscale.enable` | bool | `false` | Tailscale mesh VPN |
| `my.services.tailscale.openFirewall` | bool | `true` | Open Tailscale UDP port |
| `my.services.tailscale.exitNode` | bool | `false` | Advertise as exit node |
| `my.services.tailscale.acceptRoutes` | bool | `false` | Accept advertised subnet routes |
| `my.services.tailscale.tags` | list | `[]` | Tailscale ACL tags |
| `my.services.tailscale.mtu` | int or null | `null` | Tunnel MTU (re-asserted on tailscaled restarts + timer) |
| `my.services.tailscale.mtuReassertInterval` | str | `"5min"` | How often to re-assert tunnel MTU when `mtu` is set |
| `my.services.tailscale.ssh.enable` | bool | `false` | Static SSH config for tailnet |
| `my.services.tailscale.ssh.user` | str | — | Local user for SSH config |
| `my.services.tailscale.ssh.publicKeyPath` | path | `null` | Path to Tailscale SSH public key |
| `my.services.tailscale.ssh.extraHostConfig` | lines | `""` | Extra SSH config lines |
| `my.services.tailscale.manager.authKeys.<name>.exportPath.enable` | bool | `false` | Write auth key value to disk after terraform apply |
| `my.services.tailscale.manager.authKeys.<name>.exportPath.path` | path | `"/var/lib/tailscale-manager/keys/<name>"` | Path where key value is written |
| `my.services.tailscale.manager.authKeys.<name>.exportPath.owner` | str | `"root"` | Owner of the key file |
| `my.services.tailscale.manager.authKeys.<name>.exportPath.group` | str | `"root"` | Group of the key file |
| `my.services.tailscale.manager.authKeys.<name>.exportPath.mode` | str | `"0600"` | File permissions (octal string) |
| `my.services.tailscale.manager.authKeys.<name>.path` | path | `null` | Resolved export path (readOnly) |
| `my.services.tailscaleWatchdog.enable` | bool | `false` | Periodic Tailscale data-plane watchdog |
| `my.services.tailscaleWatchdog.interval` | str | `"10min"` | Watchdog check interval |
| `my.services.tailscaleWatchdog.autoRepair` | bool | `true` | Restart tailscaled on data-plane failure |
| `my.services.tailscaleWatchdog.alertCooldown` | int | `3600` | Min seconds between duplicate alerts |
| `my.services.tailscaleWatchdog.canaryPeers` | list of str | `[]` | Tailnet IPs probed through the tunnel for remote data-plane health (auto-select Online peer if empty) |
| `my.services.mssClamp.enable` | bool | `false` | TCP MSS clamp on mesh tunnel interfaces (MTU blackhole fix) |
| `my.services.mssClamp.mss` | int or null | `null` | MSS value (auto: tailscale MTU − 60, fallback 1140) |
| `my.services.mssClamp.interfaces` | list | `["tailscale0"]` | Tunnel interfaces to clamp |
| `my.services.mssClamp.reassertInterval` | str | `"10min"` | Timer re-assert interval |
| `my.services.mosh.enable` | bool | `false` | mosh session-persistence over flaky links |
| `my.services.mosh.package` | pkg | `pkgs.mosh` | mosh package |
| `my.services.mosh.openFirewall` | bool | `false` | Open UDP 60000-61000 (needed for ZeroTier/LAN paths) |
| `my.services.mosh.installTmux` | bool | `true` | Install tmux alongside mosh |
| `my.services.torSsh.enable` | bool | `false` | Tor onion-service SSH (zero-inbound-port last resort) |
| `my.services.torSsh.onionPort` | port | `22022` | Onion service port |
| `my.services.torSsh.localPort` | port | `22` | Local SSH port |
| `my.services.torSsh.secretKey` | path or null | `null` | Persistent v3 onion key (else Tor generates + persists) |
| `my.services.torSsh.authorizedClients` | list | `[]` | v3 client-auth public keys |
| `my.services.autosshReverse.enable` | bool | `false` | autossh phone-home reverse tunnel |
| `my.services.autosshReverse.bastion` | str | `""` | Bastion `user@host` (required when enabled) |
| `my.services.autosshReverse.remotePort` | port | `22022` | Remote port on the bastion |
| `my.services.autosshReverse.identityFile` | str | `"/root/.ssh/id_ed25519"` | SSH identity for the bastion |
| `my.services.ttyd.enable` | bool | `false` | ttyd web terminal (browser emergency console) |
| `my.services.ttyd.port` | port | `7681` | Listen port |
| `my.services.ttyd.address` | str or null | `"127.0.0.1"` | Bind IP/interface (use a ZeroTier IP for Tailscale independence) |
| `my.services.ttyd.username` | str or null | `null` | Basic-auth username |
| `my.services.ttyd.passwordFile` | path or null | `null` | Basic-auth password file (agenix path) |
| `my.services.ttyd.openFirewall` | bool | `false` | Open the port in the firewall |
| `my.services.ttyd.proxyUpstream` | bool | `true` | Register as reverse-proxy upstream |
| `my.services.ollama.enable` | bool | `false` | Ollama OCI container service |
| `my.services.ollama.image` | str | `"ollama/ollama:latest"` | Docker image |
| `my.services.ollama.dataDir` | str | `"/var/lib/ollama"` | Host data directory |
| `my.services.ollama.port` | port | `11434` | API port |
| `my.services.ollama.host` | str | `"127.0.0.1"` | Listen address |
| `my.services.ollama.backend` | enum | `"docker"` | OCI backend (docker/podman) |
| `my.services.ollama.models` | attrs | `{}` | Models to pull/configure |
| `my.services.ollama.gpu.enable` | bool | `false` | GPU passthrough |
| `my.services.ollama.gpu.type` | enum | `"nvidia"` | GPU type (nvidia/amd/intel) |
| `my.services.ollama.mcp.enable` | bool | `false` | MCP server for Cline |
| `my.services.ollama.mcp.port` | port | `3100` | MCP server port |
| `my.services.ollama.mcp.openFirewall` | bool | `false` | Open MCP port in firewall |
| `my.services.ollama.pull.retries` | int | `5` | Pull retry attempts per model |
| `my.services.ollama.pull.retryDelaySec` | int | `10` | Initial retry backoff (grows linearly) |
| `my.services.ollama.pull.restartOnFailure` | bool | `true` | Restart=on-failure on pull service |
| `my.services.ssh.enable` | bool | `false` | SSH server |
| `my.services.ssh.keyType` | str | `"ed25519"` | SSH key type |
| `my.services.ssh.keyPath` | str | — | Path to SSH key |
| `my.services.ssh.email` | str | — | Email for key comments |
| `my.services.ssh.addKeysToAgent` | bool | `true` | Add keys to agent |
| `my.services.ssh.enableAgent` | bool | `false` | Enable SSH agent |
| `my.services.udisks2.enable` | bool | `false` | UDisks2 storage management |
| `my.services.udiskie.enable` | bool | `false` | Udiskie automount (user service) |

| `my.services.natShare.enable` | bool | `false` | NAT sharing/network bridge |
| `my.services.natShare.wanInterface` | str | — | WAN interface name |
| `my.services.natShare.lanInterface` | str | — | LAN interface name |
| `my.services.nebula.enable` | bool | `false` | Nebula mesh VPN |
| `my.services.rustdesk.enable` | bool | `false` | RustDesk remote desktop |
| `my.services.brasero.enable` | bool | `false` | Brasero CD/DVD burning |
| `my.services.cachix-push.enable` | bool | `false` | Cachix binary cache pushing |
| `my.services.risuai.enable` | bool | `false` | RisuAI roleplay frontend |
| `my.services.risuai.legalConfigured` | bool | `true` | Skip ToS/Privacy Policy screen (safe for self-hosted) |
| `my.services.risuai.port` | port | `6001` | Web UI port |
| `my.services.risuai.backend` | enum | `"docker"` | OCI backend (docker/podman) |
| `my.services.risuai.ollama.enable` | bool | `false` | Auto-configure Ollama endpoint |
| `my.services.risuai.ollama.baseUrl` | str | `"http://ollama:11434"` | Ollama API URL |
| `my.services.open-webui.enable` | bool | `false` | Open WebUI AI platform |
| `my.services.open-webui.port` | port | `3000` | Web UI port |
| `my.services.open-webui.backend` | enum | `"docker"` | OCI backend (docker/podman) |
| `my.services.open-webui.ollama.enable` | bool | `false` | Connect to local Ollama |
| `my.services.open-webui.webSearch.enable` | bool | `false` | Web search for RAG |
| `my.services.open-webui.rag.embeddingModel` | str | `""` | RAG embedding model |
| `my.services.letta.enable` | bool | `false` | Letta stateful agent memory platform |
| `my.services.letta.port` | port | `8283` | API port |
| `my.services.letta.backend` | enum | `"docker"` | OCI backend (docker/podman) |
| `my.services.letta.ollama.enable` | bool | `false` | Use Ollama as LLM backend |
| `my.services.letta.database.type` | enum | `"sqlite"` | Database (sqlite/postgres) |
| `my.services.jan.enable` | bool | `false` | Jan desktop ChatGPT alternative |
| `my.services.jan.apiServer.enable` | bool | `false` | OpenAI-compatible API server |
| `my.services.jan.apiServer.port` | port | `1337` | API server port |
| `my.services.jan.ollama.enable` | bool | `false` | Auto-configure Ollama model source |
| `my.services.chatterbox-tts.enable` | bool | `false` | Chatterbox TTS server |
| `my.services.chatterbox-tts.port` | port | `8004` | API port |
| `my.services.chatterbox-tts.host` | str | `"127.0.0.1"` | Listen address |
| `my.services.chatterbox-tts.backend` | enum | `"cpu"` | Compute backend (cpu/cuda/rocm) |
| `my.services.chatterbox-tts.model` | enum | `"chatterbox-turbo"` | Model type |
| `my.services.chatterbox-tts.openFirewall` | bool | `false` | Open port in firewall |
| `my.services.chatterbox-tts.stateDir` | str | `"/var/lib/chatterbox-tts"` | Persistent state directory |
| `my.services.gitRepoSync.enable` | bool | `false` | Git repository sync service |
| `my.services.gitRepoSync.user` | str | — | User for sync timers |
| `my.services.gitRepoSync.repos` | attrs | `{}` | Repositories to sync |
| `my.services.opencodeWeb.enable` | bool | `false` | opencode web — browser UI for opencode (one systemd instance per synced repo) |
| `my.services.opencodeWeb.user` | null/str | `null` | User to run the servers as (must have opencode configured) |
| `my.services.opencodeWeb.repos` | list of str | `["nix-config"]` | gitRepoSync repo names to serve |
| `my.services.opencodeWeb.instances.<repo>.port` | null/port | `null` | Per-instance port (auto: basePort + index) |
| `my.services.opencodeWeb.instances.<repo>.servePort` | null/port | `null` | Per-instance tailnet HTTPS port (auto: tailnetServe.basePort + index) |
| `my.services.opencodeWeb.instances.<repo>.hostname` | null/str | `null` | Per-instance bind address |
| `my.services.opencodeWeb.instances.<repo>.openFirewall` | null/bool | `null` | Open this port in the firewall |
| `my.services.opencodeWeb.instances.<repo>.extraArgs` | list | `[]` | Extra `opencode web` args (e.g. `--cors`) |
| `my.services.opencodeWeb.basePort` | port | `4200` | First auto-allocated port |
| `my.services.opencodeWeb.hostname` | str | `"127.0.0.1"` | Default bind address |
| `my.services.opencodeWeb.openFirewall` | bool | `false` | Open instance ports in the firewall |
| `my.services.opencodeWeb.passwordFile` | null/path | `null` | File with `OPENCODE_SERVER_PASSWORD` (basic auth) |
| `my.services.opencodeWeb.tailnetServe.enable` | bool | `true` | Expose instances on the tailnet via `tailscale serve` |
| `my.services.opencodeWeb.tailnetServe.basePort` | port | `8443` | First tailnet serve HTTPS port |
| `my.services.opencodeWeb.dashboard.enable` | bool | `true` | Add an OpenCode section to the proxy dashboard |
| `my.services.opencodeWeb.dashboard.baseUrl` | str | `"http://localhost"` | Base URL for dashboard instance links |
| `my.services.proxy.dashboard.opencode` | list | `[]` | OpenCode instances shown in the dashboard (populated by opencode-web) |
| `my.services.proxy.systemMetrics.opencodeGo.usageJsonFile` | null/path | `null` | OpenCode Go usage snapshot merged into dashboard metrics.json and rendered as usage bars |
| `my.services.xmltv.enable` | bool | `false` | XMLTV EPG grabber service for UK Freeview TV listings |
| `my.services.xmltv.package` | package | `null` | XMLTV package to use |
| `my.services.xmltv.grabber` | str | `"tv_grab_uk_freeview"` | XMLTV grabber script |
| `my.services.xmltv.outputPath` | path | `"/var/lib/xmltv/epg.xml"` | XMLTV file output path |
| `my.services.xmltv.timerInterval` | str | `"daily"` | EPG refresh interval |
| `my.services.xmltv.days` | int | `7` | Days of EPG data to grab |
| `my.services.xmltv.serveViaHttp` | bool | `false` | Serve XMLTV via HTTP |
| `my.services.xmltv.httpPort` | port | `8889` | HTTP server port |
| `my.services.xmltv.configure.region` | nullOr str | `null` | Freeview region ID |
| `my.services.xmltv.configure.channelFormat` | enum | `"number"` | Channel ID format |
| `my.services.xmltv.configure.channels` | list of str | `[]` | Freeview channels to include |
| `my.services.hedgedoc.enable` | bool | `false` | HedgeDoc collaborative markdown |
| `my.services.netboot.enable` | bool | `false` | PXE netboot server (DHCP+TFTP+HTTP) |
| `my.services.netboot.serveMode` | enum | `"cli"` | `"cli"` = interactive CLI tool, `"daemon"` = persistent services |
| `my.services.netboot.interface` | str | `"eth0"` | Network interface to bind to |
| `my.services.netboot.serverAddress` | str | `"192.168.100.1"` | Static IP for the PXE server |
| `my.services.netboot.subnetPrefix` | int | `24` | Subnet prefix length |
| `my.services.netboot.dhcpRange` | str | `"192.168.100.100,192.168.100.150"` | DHCP lease range |
| `my.services.netboot.dhcpLeaseTime` | str | `"12h"` | DHCP lease duration |
| `my.services.netboot.tftpRoot` | path | `"/srv/tftp"` | TFTP root directory |
| `my.services.netboot.httpRoot` | path | `"/srv/pxe"` | HTTP root directory |
| `my.services.netboot.windows.enable` | bool | `false` | Enable Windows installer PXE boot |
| `my.services.netboot.windows.bootDir` | path | `"/srv/pxe/windows"` | Windows boot files directory |
| `my.services.netboot.nixos.enable` | bool | `false` | Enable NixOS installer PXE boot |
| `my.services.netboot.nixos.ipxeUrl` | str | upstream URL | NixOS netboot iPXE URL |
| `my.services.netboot.nixos.label` | str | `"NixOS Unstable"` | Display name for NixOS stage |
| `my.services.netboot.machines` | attrs | `{}` | Per-machine netboot definitions |
| `machines.<name>.windows.unattended.enable` | bool | `false` | Unattended Windows install with autounattend.xml |
| `machines.<name>.windows.unattended.edition` | str | `"Windows 11 Pro"` | Windows edition to install |
| `machines.<name>.windows.unattended.localUser` | str | `"nixos"` | Local admin username |
| `machines.<name>.windows.unattended.password` | str | `"nixos"` | Plaintext admin password (exposed over HTTP) |
| `machines.<name>.windows.unattended.passwordFile` | path | `null` | Read password from file at eval time |
| `machines.<name>.windows.unattended.timeZone` | str | `"GMT Standard Time"` | Windows timezone |
| `machines.<name>.windows.unattended.computerName` | str | — | Windows computer name |
| `machines.<name>.windows.unattended.disableRecovery` | bool | `true` | Disable recovery partition |
| `machines.<name>.nixos.autoInstall.enable` | bool | `false` | Automated NixOS install via custom netboot |
| `machines.<name>.nixos.autoInstall.diskoConfig` | raw | `{}` | disko configuration attrset |
| `machines.<name>.nixos.autoInstall.nixosConfig` | str | `""` | NixOS module expression for target system |
| `my.services.python-tofu.enable` | bool | `false` | Enable the python-tofu GCP/OpenTofu reconciler (upstream `services.python-tofu.*`) |
| `my.services.python-tofu.stack` | null/attrs | `null` | Nix-declared GCP stack (upstream `nix/stack.nix` option tree) |
| `my.services.python-tofu.stackFile` | null/path | `null` | Nix module declaring the stack (for `imports`/`mkMerge`) |
| `my.services.python-tofu.credentialsFile` | null/str | `"/run/agenix/gcloud-auth"` | Exported as `GOOGLE_APPLICATION_CREDENTIALS`; `null` = use ADC |
| `my.services.python-tofu.applyOnRebuild` | bool | `false` | Apply the stack on activation (`apply` + `--auto-approve`) |

## my.virtualisation.* (Virtualization)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.virtualisation.docker.enable` | bool | `false` | Docker container runtime |
| `my.virtualisation.docker.enableOnBoot` | bool | `true` | Start on boot |
| `my.virtualisation.docker.enableNvidiaContainerToolkit` | bool | `false` | NVIDIA Container Toolkit |
| `my.virtualisation.docker.package` | package | `pkgs.docker` | Docker package |
| `my.virtualisation.docker.extraOptions` | str | `""` | Extra daemon options |
| `my.virtualisation.docker.extraPackages` | list | `[]` | Extra packages in PATH |
| `my.virtualisation.docker.listenOptions` | list | `["/run/docker.sock"]` | Listen addresses |
| `my.virtualisation.docker.liveRestore` | bool | `true` | Keep containers running on restart |
| `my.virtualisation.docker.logDriver` | enum | `"journald"` | Logging driver |
| `my.virtualisation.docker.storageDriver` | null/enum | `null` | Storage driver |
| `my.virtualisation.docker.autoPrune.enable` | bool | `false` | Auto cleanup |
| `my.virtualisation.docker.dataRoot` | null/path | `null` | Data directory |
| `my.virtualisation.docker.rootless.enable` | bool | `false` | Rootless mode |
| `my.virtualisation.waydroid.enable` | bool | `false` | Waydroid Android container |

## my.system.* (System Settings)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.system.audio.enable` | bool | `false` | PipeWire audio |
| `my.system.bluetooth.enable` | bool | `false` | Bluetooth support |
| `my.system.location.enable` | bool | `false` | Timezone/geolocation |
| `my.system.location.timeZone` | str | — | Timezone (e.g., "GB") |
| `my.system.location.latitude` | float | — | Latitude for redshift |
| `my.system.location.longitude` | float | — | Longitude for redshift |
| `my.system.userDefaults.enable` | bool | `false` | User default applications |
| `my.system.nix-ld.enable` | bool | `false` | nix-ld loader — run unpatched ELF binaries (Zed's downloaded language servers, ruff, generic Node) |
| `my.system.nix-ld.libraries` | list | `[]` | Libraries *appended* to nixpkgs' default nix-ld set |
| `my.programs.zed-editor.extraPackages` | list | `[]` | Packages on Zed's PATH only (zed is off by default; set `[ pkgs.nixd ]` when enabling it for the `nix` extension) |

## my.desktop.gnome.* (GNOME Desktop)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.desktop.gnome.enable` | bool | `false` | GNOME desktop |
| `my.desktop.gnome.favoriteApps` | list | — | Favorite apps in dash |
| `my.desktop.gnome.workspaceNames` | list | `[]` | Workspace names |
| `my.desktop.gnome.enableHotCorners` | bool | `true` | Hot corners |
| `my.desktop.gnome.backgroundImage` | path | `null` | Background image |
| `my.desktop.gnome.gtkTheme` | str | — | GTK theme |
| `my.desktop.gnome.iconTheme` | str | — | Icon theme |
| `my.desktop.gnome.cursorTheme` | str | — | Cursor theme |
| `my.desktop.gnome.fontName` | str | — | UI font |
| `my.desktop.gnome.fontMonospace` | str | — | Monospace font |
| `my.desktop.gnome.numWorkspaces` | int | `4` | Number of workspaces |

## my.theming.* (Central Colour / Theme Infrastructure)

Single source of truth for the system palette. Set `theming.scheme` in the
repo-root `config.nix`; every module reads `my.theming.colors.*`. Full docs:
[`lib/README.md`](lib/README.md).

NixOS (`modules/nixos/theming/`) and Home Manager (`modules/home/theming/`)
declare the same read-only options; all are derived, never set by hand.

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.theming.colors` | attrs | derived | Resolved palette — roles, `terminal`, `base16`, `onBackground` |
| `my.theming.lib` | raw | derived | Pure colour maths (`my.theming.lib.color.*`) |
| `my.theming.scheme` | str | derived | Active scheme slug, e.g. `catppuccin-mocha` |
| `my.theming.polarity` | `dark`/`light` | derived | Polarity of the active scheme |
| `my.theming.schemes` | list | derived | Every available scheme slug |
| `my.theming.schemeUnderscored` | str | derived | Slug with `-`→`_` (Home Manager only, for helix) |

Selected `my.theming.colors` keys: `background`, `surface`,
`backgroundPanel`, `backgroundElement`, `backgroundHover`,
`backgroundSelected`, `foreground`, `foregroundMuted`, `foregroundSubtle`,
`border`, `borderSubtle`, `borderStrong`, `borderActive`, `accent`,
`accentAlt`, `accentMuted`, `success`, `warning`, `error`, `info`, `cursor`,
`selection`, `selectionText`, `diffAdded`, `diffRemoved`, `diffModified`,
`syntaxKeyword`, `syntaxFunction`, `syntaxString`, `syntaxNumber`,
`syntaxType`, `syntaxComment`, `syntaxOperator`, `onBackground`, plus
`terminal.{black,red,green,yellow,blue,magenta,cyan,white,bright*}`.

Flake-level input (repo-root `config.nix`, not a `my.*` option):

| Setting | Type | Default | Description |
|---------|------|---------|-------------|
| `theming.scheme` | str | `catppuccin-mocha` | Scheme to use, from `lib/schemes/` |
| `theming.overrides` | attrs | `{}` | Per-slot / per-role colour overrides |

## my.secrets.* (Secrets Management)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.secrets.enable` | bool | `false` | Enable agenix secrets |
| `my.secrets.catalog` | attrs | `{}` | Secret catalog definitions |

## my.homeManager.* (Home Manager Integration)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.homeManager.enable` | bool | `false` | Enable Home Manager |
| `my.homeManager.extraConfig` | attrs | `{}` | Extra HM configuration |

## my.build.* (Build Configuration)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.build.default` | package | — | Default package target |

## my.programs.opencode.* (OpenCode AI Agent)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.programs.opencode.enable` | bool | `false` | OpenCode AI coding agent |
| `my.programs.opencode.package` | package | `pkgs.opencode` | Package |
| `my.programs.opencode.enableMcpIntegration` | bool | `false` | Forward MCP servers |
| `my.programs.opencode.model` | null/str | `null` | Default model shorthand |
| `my.programs.opencode.share` | null/enum | `null` | Session sharing mode |
| `my.programs.opencode.autoupdate` | null/bool/enum | `null` | Auto-update behavior |
| `my.programs.opencode.smallModel` | null/str | `null` | Lightweight task model |
| `my.programs.opencode.defaultAgent` | null/str | `null` | Default agent |
| `my.programs.opencode.shell` | null/str | `null` | Shell for terminal |
| `my.programs.opencode.snapshot` | null/bool | `null` | Track file changes |
| `my.programs.opencode.settings` | attrs | `{}` | Verbatim JSON config |
| `my.programs.opencode.context` | lines/path | `""` | Global instructions |
| `my.programs.opencode.commands` | attrs | `{}` | Custom slash-commands |
| `my.programs.opencode.agents` | attrs | `{}` | Agent configurations |
| `my.programs.opencode.themes` | attrs | `{}` | Custom themes |
| `my.programs.opencode.tui` | attrs | `{}` | TUI configuration |
| `my.programs.opencode.skills` | attrs | `{}` | Custom skills |
| `my.programs.opencode.tools` | attrs | `{}` | Custom tools |
| `my.programs.opencode.mcp` | attrs | `{}` | MCP server configs |
| `my.programs.opencode.extraPackages` | list | `[]` | Extra PATH packages |
| `my.programs.opencode.enableLsp` | bool | `false` | Enable LSP support |
| `my.programs.opencode.openai.keyFile` | null/path | `null` | OpenAI API key |
| `my.programs.opencode.anthropic.keyFile` | null/path | `null` | Anthropic API key |
| `my.programs.opencode.google.keyFile` | null/path | `null` | Google AI key |
| `my.programs.opencode.groq.keyFile` | null/path | `null` | Groq API key |
| `my.programs.opencode.mistral.keyFile` | null/path | `null` | Mistral API key |
| `my.programs.opencode.xai.keyFile` | null/path | `null` | xAI API key |
| `my.programs.opencode.together.keyFile` | null/path | `null` | Together AI key |
| `my.programs.opencode.openrouter.keyFile` | null/path | `null` | OpenRouter key |
| `my.programs.opencode.fireworks.keyFile` | null/path | `null` | Fireworks AI key |
| `my.programs.opencode.cerebras.keyFile` | null/path | `null` | Cerebras key |
| `my.programs.opencode.clarifai.patFile` | null/path | `null` | Clarifai PAT |
| `my.programs.opencode.opencode-go.keyFile` | null/path | `null` | OpenCode Go key |
| `my.programs.opencode.opencode-go.usage.enable` | bool | `false` | `opencode-go-usage` CLI + 5-min cache refresher (writes `~/.cache/opencode/go-usage.json`) |
| `my.programs.opencode.opencode-zen.keyFile` | null/path | `null` | OpenCode Zen key |
| `my.programs.opencode.azure.keyFile` | null/path | `null` | Azure OpenAI key |
| `my.programs.opencode.azure.endpoint` | null/str | `null` | Azure endpoint |
| `my.programs.opencode.azure.deployment` | null/str | `null` | Azure deployment |
| `my.programs.opencode.ollamaModels` | attrs | `{}` | Ollama models config |
| `my.programs.opencode.ollamaBaseURL` | str | `"http://127.0.0.1:11434/v1"` | Ollama URL |

## my.programs.aider.* (Aider AI)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.programs.aider.enable` | bool | `false` | Aider AI assistant |
| `my.programs.aider.package` | package | `pkgs.aider-chat` | Package |
| `my.programs.aider.model` | str | — | Default model |
| `my.programs.aider.apiKey` | str | — | API key |
| `my.programs.aider.settings` | attrs | `{}` | Additional settings |

## my.programs.cline.* (Cline VSCode Extension)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.programs.cline.enable` | bool | `false` | Cline AI coding |
| `my.programs.cline.package` | package | — | VSCode extension |
| `my.programs.cline.settings` | attrs | `{}` | Extension settings |

## services.sillytavern-nixos.* (SillyTavern — upstream namespace)

The SillyTavern module is a thin wrapper around the upstream
`github:Cairnstew/SillyTavern` flake, so its options live in the UPSTREAM
namespace `services.sillytavern-nixos.*`, not under `my.*`. (`services.sillytavern`
belongs to nixpkgs' own module and is not enabled by this config.)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `services.sillytavern-nixos.enable` | bool | `false` | SillyTavern AI chat |
| `services.sillytavern-nixos.config.port` | port | `8000` | Listen port |
| `services.sillytavern-nixos.users.<name>.passwordFile` | path | `null` | Password file for a seeded account |
| `services.sillytavern-nixos.settings.common` | attrs | `{}` | `settings.json` seeded into every account |
| `services.sillytavern-nixos.presets.common` | attrs | `{}` | Named presets (textgen, instruct, context, sysprompt, reasoning, themes…) |
| `services.sillytavern-nixos.extensions.<name>` | attrs | `{}` | Third-party extension, pinned by `url` + `rev` |
| `services.sillytavern-nixos.plugins.<name>` | attrs | `{}` | Server-side plugin, pinned by `url` + `rev` |

## my.programs.direnv.secretFiles.* (direnv Secrets)

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `my.programs.direnv.secretFiles.<name>.vars` | attrs | `{}` | Environment variables from secrets |
| `my.programs.direnv.secretFiles.<name>.paths` | attrs | `{}` | Path variables from secrets |
