# modules/AGENT.md — Module Structure, Schema & Type Directives

> **Scope:** Everything under `modules/<category>/`  
> **Authority:** Overrides `AGENTS.md` (repo root) where specific.  
> **Goal:** Every module is a self-contained, testable, machine-describable unit.

---

## Table of Contents

1. [Module Layout](#1-module-layout)
2. [File Responsibilities](#2-file-responsibilities)
3. [Per-Category Directives](#3-per-category-directives)
   - [3.1 NixOS Modules (`modules/nixos/`)](#31-nixos-modules-modulesnixos)
   - [3.2 nix-darwin Modules (`modules/darwin/`)](#32-nix-darwin-modules-modulesdarwin)
   - [3.3 Home Manager Modules (`modules/home/`)](#33-home-manager-modules-moduleshome)
   - [3.4 flake-parts Modules (`modules/flake-parts/`)](#34-flake-parts-modules-modulesflake-parts)
4. [`meta.nix` — Machine-Readable Contract](#4-metanix--machine-readable-contract)
5. [`tests.nix` — Required Testing](#5-testsnix--required-testing)
6. [`README.md` — Human Documentation](#6-readmemd--human-documentation)
7. [`.envrc` & Development Environment](#7-envrc--development-environment)
8. [The `my.*` Namespace](#8-the-my-namespace)
9. [Import Topology](#9-import-topology)
10. [Flat-File → Directory Migration](#10-flat-file--directory-migration)
11. [Failure Modes (Hard Gates)](#11-failure-modes-hard-gates)
12. [Design Philosophy](#12-design-philosophy)
13. [Self-Improvement](#13-self-improvement)

---

## 1. Module Layout

A module **must** be a directory when it declares more than a handful of
options or when it mixes concerns (systemd services, home-manager config,
hardware tweaks, etc.).  Flat files (`modules/nixos/foo.nix`) are tolerated
for trivial one-liners but should be migrated to directories as soon as they
grow.

### 1.1 Directory Schema

```text
modules/<category>/<name>/
├── default.nix      # Entrypoint. Imports only. No logic.
├── meta.nix         # Machine-readable contract (Section 4)
├── tests.nix        # Required tests (Section 5)
├── README.md        # Human documentation (Section 6)
├── options.nix      # Option declarations under `my.*`
├── config.nix       # Main config implementation (`config = lib.mkIf cfg.enable { … }`)
├── theme.nix        # Theming side-car for GUI/TUI/Web modules (Section 2.2)
├── services.nix     # systemd / launchd units, timers, sockets
├── packages.nix     # `environment.systemPackages` or `home.packages`
├── hardware.nix     # Kernel modules, firmware, udev rules (NixOS only)
├── home.nix         # Home-manager sub-module (imported into `home-manager.users.<name>`)
├── secrets.nix      # `age.secrets` declarations
└── …                # Any other logical side-cars
```

**Agent rule:** `default.nix` is an **import manifest**.  It contains `imports`
and nothing else.  All implementation lives in side-cars.

### 1.2 Minimal Example

```nix
# modules/nixos/example/default.nix
{ lib, ... }:
{
  imports = [
    ./options.nix
    ./config.nix
    ./services.nix
    ./tests.nix
  ];
}
```

```nix
# modules/nixos/example/meta.nix
{
  name = "example";
  description = "Minimal example module demonstrating the schema";
  category = "demo";
  tags = [ "demo" "example" ];
  provides = [ "my.services.example" ];
  complexity = "simple";
  tested = true;
}
```

---

## 2. File Responsibilities

| File | Responsibility | Hard rule |
|------|----------------|-----------|
| `default.nix` | Import manifest | **No logic.** Only `imports = [ … ]`. |
| `meta.nix` | Machine-readable metadata | Must evaluate to an attrset (Section 4). |
| `options.nix` | Declare `my.*` options | Never declare outside `my.*` (with one exception — see Section 3.4). |
| `config.nix` | Main implementation | Use `lib.mkIf cfg.enable`. Keep under 150 lines; split if larger. |
| `theme.nix` | Theming for this app | Owns `my.<namespace>.theme`; no colour code elsewhere. (Section 2.2) |
| `services.nix` | systemd / launchd units | Only service-related config. |
| `packages.nix` | Package lists | Keep `environment.systemPackages` or `home.packages` here. |
| `hardware.nix` | Kernel, firmware, udev (NixOS) | Anything that touches `boot`, `hardware`, or `services.udev`. |
| `home.nix` | Home-manager integration | Imported via `home-manager.sharedModules` or per-user `imports`. |
| `secrets.nix` | agenix secret wiring | Declare `age.secrets.<name>` and bind paths to options. |
| `tests.nix` | Tests & assertions | Must be imported by `default.nix`. (Section 5) |
| `README.md` | Human docs | Markdown, concise, includes usage example. (Section 6) |

### 2.1 Splitting Guidelines

* **> 150 lines in `config.nix`** → extract `services.nix`, `packages.nix`, or `hardware.nix`.
* **> 10 options** → extract `options.nix`.
* **Mixing system + home config** → extract `home.nix`.
* **Secrets referenced** → extract `secrets.nix`.
* **More than one systemd / launchd unit** → extract `services.nix`.
* **Any GUI/TUI/Web UI surface** → extract `theme.nix` (Section 2.2).

### 2.2 `theme.nix` — application theming (UI modules only)

Every module that renders a GUI, TUI or Web UI and has a real declarative
theming surface gets exactly one `theme.nix`. It is imported by `default.nix`
(or by `home.nix` for the Home-Manager side of a NixOS module), declares the
app's `theme` option, and applies the repo palette:

```nix
{ config, lib, ... }:

let
  cfg = config.my.programs.<app>;
  themeLib = import ../../../lib/theme.nix { inherit lib; };
  theme = cfg.theme;
  p = theme.palette;
in
{
  # Declared here, not in options.nix: all theming lives in one file.
  options.my.programs.<app>.theme = themeLib.mkAppTheme {
    base = config.my.theming.colors;     # my.theming.colors in both NixOS + HM
    # extraOptions = { … };             # app-specific knobs (opacity, extraCss…)
  };

  config = lib.mkIf (cfg.enable && theme.enable) {
    # map p.* onto this app's own theme format
  };
}
```

Hard rules:

* `theme.enable` defaults to `true`; it is the per-app escape hatch, never the
  app's own `enable`.
* `theme.nix` never enables the program and never writes colours that are not
  derived from `theme.palette` (documented brand colours excepted).
* `options.nix` must not declare `theme`; `config.nix` must not contain colour
  code.
* No hex literals: use roles (`p.accent`, `p.foregroundMuted`, …).
  `tests/theme-literals_test.nix` enforces this repo-wide — a `#rrggbb` under
  `modules/` fails the nixtest suite unless it is in a `theme.nix`, a
  `*/theming/` module, `modules/flake-parts/theming.nix`, or the documented
  brand allow-list.
* Works on hosts without stylix (server/wsl): never read `config.stylix.*`.
* If stylix already targets the app, one owner only — disable the stylix target
  in the same commit (see `modules/nixos/stylix/config.nix` zed target).

A UI module with **no** declarative surface records
`meta.theme = { kind = …; mechanism = "none"; reason = …; }` instead of shipping
a no-op file. `tests/theme-coverage_test.nix` enforces both directions.

Nested submodules (`modules/nixos/hyprland/bar/`, …) follow the same contract:
their own `theme.nix` plus a **minimal** `meta.nix` theme record — identity
(`name`/`provides`) stays in the parent module's `meta.nix`, because the parent
is the flake output. The coverage test walks the tree recursively, so a nested
`theme.nix` is enforced exactly like a top-level one; put shared assertions in
the parent module's `tests.nix`.

---

## 3. Per-Category Directives

Each module category targets a different evaluation context.  The following
sections describe the specific conventions, allowed subsystems, and common
pitfalls for each.

### 3.1 NixOS Modules (`modules/nixos/`)

**Evaluation context:** NixOS system closures (`nixosConfigurations.*`).

| Concern | Directive |
|---------|-----------|
| **Options** | Must live under `my.*`. Never declare top-level `services.foo` or `programs.bar`. |
| **Packages** | Global packages via `environment.systemPackages` (place in `packages.nix`). |
| **Services** | Prefer `systemd` units/timers/sockets (place in `services.nix`). Avoid custom background scripts or Cron when systemd covers the use case. |
| **Hardware** | Kernel params, firmware, udev rules in `hardware.nix`. Keep boot-related config separate from runtime services. |
| **Users** | Declare `users.users.<name>` and `users.groups.<name>` in `config.nix` or a dedicated `users.nix` if complex. |
| **Networking** | Firewall rules via `networking.firewall.*`, interfaces via `networking.interfaces.*`. |
| **Activation** | Use `system.activationScripts` for one-time setup that must happen before boot finishes. |
| **Secrets** | Reference `config.age.secrets.<name>.path` (usually imported from `modules/nixos/secrets`). Never inline plaintext secrets. |
| **Cross-module wiring** | Do NOT import `home-manager.sharedModules` inside a NixOS module. Instead, expose options that a host config wires into `home-manager.users.<name>.my.*`. |
| **Tests** | L0 assertions, L1 systemd probes, and L2 smoke test units are available. |

**Agent rule:** If a NixOS module needs HM integration, declare the HM
options in a separate `modules/home/<name>.nix` (or `home.nix` side-car) so
the same feature works in standalone Home Manager configurations.

---

### 3.2 nix-darwin Modules (`modules/darwin/`)

**Evaluation context:** nix-darwin system closures (`darwinConfigurations.*`).

| Concern | Directive |
|---------|-----------|
| **Options** | Must live under `my.*`. |
| **System Defaults** | macOS preferences via `system.defaults.*` (NSGlobalDomain, dock, finder, trackpad, etc.). |
| **GUI Apps** | Prefer `homebrew.casks` for macOS-native GUI applications; use `environment.systemPackages` for CLI tools. |
| **Services** | Use `launchd` agents (`launchd.agents.*`) instead of systemd. Place them in `services.nix`. |
| **Nix Daemon** | Configure the multi-user Nix daemon via `nix.*` (e.g., `nix.settings.extra-nix-path`). |
| **Security** | Touch-ID sudo via `security.pam.enableSudoTouchId`; keychain via `security.pki.*`. |
| **Packages** | `environment.systemPackages` works like NixOS, but be aware of macOS-specific `pkgs.darwin` packages. |
| **Tests** | Rely on L0 assertions and L2 smoke tests. |

**Agent rule:** The darwin configuration is currently dormant but wired.
Keep modules aligned with NixOS equivalents where possible so shared
patterns (e.g. `my.programs.<name>`) translate easily when the darwin host is
reactivated.

---

### 3.3 Home Manager Modules (`modules/home/`)

**Evaluation context:** User environments, both NixOS-managed and standalone
Home Manager (`homeConfigurations.*`).

| Concern | Directive |
|---------|-----------|
| **Options** | Must live under `my.*`. |
| **Packages** | User packages via `home.packages`. Do NOT touch `environment.systemPackages`. |
| **Managed Programs** | If Home Manager provides a module (e.g. `programs.firefox`, `programs.vscode`), prefer `programs.<name>.enable` over manual config files. |
| **Dotfiles** | Use `xdg.configFile.<name>.source` / `.text` or `home.file.<path>.source`. Avoid raw string concatenation when the HM module already manages the target file. |
| **User Services** | On NixOS you may declare `systemd.user.services.*` in a side-car imported by `home-manager.sharedModules`. On standalone HM these still evaluate but only activate if the host runs systemd. |
| **Shells** | Configure `programs.zsh.*`, `programs.bash.*`, or `programs.fish.*` rather than writing static `~/.zshrc` fragments. |
| **Secrets** | Per-user secrets via `my.programs.direnv.secretFiles` (see root `AGENTS.md` §6.4 Secrets Handling). |
| **Activation** | Use `home.activation.<name>` for one-shot setup that runs during `home-manager switch`. |
| **System references** | **Never** reference `config.system.*`, `services.*`, `boot.*`, or `hardware.*` — these do not exist in standalone Home Manager. |
| **Tests** | Smoke tests should validate `home.file` source paths and activation script idempotency. |

**Agent rule:** A Home Manager module must be safe for both
`home-manager.users.<name>` (inside a NixOS config) and a standalone
`configurations/home/<name>.nix` (dir not yet present — dormant). Do not assume NixOS-level state exists.

---

### 3.4 flake-parts Modules (`modules/flake-parts/`)

**Evaluation context:** The flake itself — outputs, `perSystem`, packages, apps,
devShells, and exported modules.

| Concern | Directive |
|---------|-----------|
| **Options** | **Exempt** from the `my.*` rule when configuring the flake *itself* (e.g. `me`, `tailnet`, `ollamaModels`). However, options that control per-host behavior **must** still live under `my.*` so that NixOS/darwin/home modules can consume them. |
| **`perSystem`** | Use `perSystem = { system, pkgs, ... }:` for packages, apps, checks, devShells, and formatter. These are evaluated once per supported platform. |
| **`flake.*`** | Use `flake.nixosModules.*`, `flake.homeModules.*`, `flake.overlays.*` to export reusable modules. Do NOT instantiate NixOS system config directly here (e.g. do not set `services.foo.enable` at the flake level). |
| **Autoload** | `flake.nix` imports **all** `.nix` files in this directory automatically, plus any subdirectory containing a `default.nix`. Any new file or subdirectory becomes a live flake module. |
| **Identity Pattern** | `config.nix` (repo root) is imported by `modules/flake-parts/config.nix`. Extend the submodule there when adding new identity fields; consume via `config.me.*` / `config.tailnet.*`. |
| **`pkgs` wiring** | Use the existing `_module.args.pkgs` pattern in `perSystem` (see this document's §3.4 flake-parts Modules). Do not shadow `pkgs` with a custom import unless you are adding overlays. |
| **Manual Wiring** | Packages/apps are often exposed explicitly in `perSystem.packages` / `perSystem.apps` (see `packages.nix` and `ventoy/` for examples). Autowiring does not cover these. |
| **Cross-flake inputs** | Use `inputs.<name>` sparingly; prefer forwarding via `follows` to keep closure sizes small. Declare primary inputs in `nixos-flake.nix` under `nixos-unified.primary-inputs`. |
| **Tests** | Validate via `nix flake check`. |

**Agent rule:** A flake-parts module configures the flake, not a machine.
Keep system-level implementation in `modules/nixos/` or `modules/home/` and
only export wiring here.

---

## 4. `meta.nix` — Machine-Readable Contract

`meta.nix` is evaluated independently of the module logic.  It must be a pure
attrset (no function arguments) so that agents and autowirers can read it
cheaply.

### 4.1 Schema

```nix
{
  # Identity
  name        = "docker";          # basename of the directory
  description = "Docker OCI runtime and daemon configuration.";
  category    = "containers";      # logical grouping: networking, desktop, media, etc.
  tags        = [ "containers" "virtualization" "docker" ];

  # What this module provides (option paths it owns)
  provides    = [ "my.virtualisation.docker" ];

  # What this module expects to exist (soft dependencies for agent reasoning)
  expects     = [ "my.networking.firewall" ];

  # Complexity hint for agents
  complexity  = "simple";          # simple | medium | complex

  # Test coverage
  tested      = true;              # true if tests.nix has meaningful coverage

  # Optional: theming surface (GUI/TUI/Web modules only — see §2.2).
  # `file` is omitted when mechanism = "none"; `reason` then records why a UI
  # module has no declarative theming surface, so it is not re-investigated.
  # A nested submodule (hyprland/bar, …) declares this block in its own
  # meta.nix and nothing else; its identity stays in the parent's meta.nix.
  theme = {
    kind      = "gui";             # gui | tui | web
    mechanism = "generated";       # native | generated | css-inject | stylix | none
    file      = "theme.nix";       # omit when mechanism = "none"
    # reason  = "no supported custom-CSS hook";  # required for "none"
  };

  # Optional: link to upstream docs
  homepage    = "https://docs.docker.com";

  # Optional: who maintains this (GitHub handle or name)
  maintainer  = "seanc";

  # Optional: external upstream this module wraps/vendors/consumes.
  # Declared ONLY for modules whose implementation (or data) lives in a repo
  # outside this flake. Consumed by .opencode/tools/nix-modules.ts (rendered
  # as the `upstream:` line).
  upstream = {
    repo       = "github:Cairnstew/agenix-manager";  # upstream source
    mode       = "wrapped";  # wrapped | vendored | input
    flakeInput = "agenix-manager";  # flake input to nix flake lock --update-input after an upstream push (optional)
  };

  # Autowiring hints (consumed by future tooling, ignored by Nix today)
  autowire = {
    enable   = true;
    priority = 100;                # lower = imported earlier. Default 100.
  };
}
```

**`upstream.mode` semantics** — how this repo consumes the upstream:

| mode | meaning | where upstream work happens | layer-2 handling |
|---|---|---|---|
| `wrapped` | This module wires config around an upstream module/package/CLI consumed via flake input or package. Local `config.nix` editing is legitimate; **implementation changes belong upstream**. | the upstream repo's own checkout, then re-pin `flakeInput` | README "Upstream" note (no file banner) |
| `vendored` | This repo carries a copy of an upstream artifact. Local edits to that artifact are **forbidden** (hash-guarded). | upstream, then re-vendor | "DO NOT EDIT — vendored" banner on the artifact + hash-guard nixtest |
| `input` | Upstream is consumed only as a data/source input; there is no local copy to edit. | the upstream source, then update the pin | no banner, no guard |

### 4.2 Agent Rules for `meta.nix`

* **Must** evaluate without importing `default.nix`.
* **Must** be kept in sync with `options.nix`.  If an option moves or is
  renamed, update `provides`.
* **Must not** contain executable logic, `import`s, or references to `pkgs` /
  `config`.
* **`theme` must match the tree.** If `meta.nix` declares
  `theme.file = "theme.nix"`, that file exists, is imported by `default.nix`
  (or `home.nix`), and owns the module's `theme` option. A module with
  `mechanism = "none"` must not ship `theme.nix`. Enforced by
  `tests/theme-coverage_test.nix`.
* **Check `upstream` FIRST before editing any module.** Before opening a
  module's implementation, run `nix-modules` (or read its `meta.nix`) and look
  at the `upstream:` line. If it names an upstream repo, implementation
  changes belong there: edit the upstream checkout, push, then update the pin
  (`nix flake lock --update-input <flakeInput>` if set) or re-vendor. Only
  config-wiring stays local. Do not brute-force a local change when an
  upstream path is declared — local edits to a `vendored` artifact fail CI
  (hash-guard).
* **Re-read the upstream option surface after `nix flake update <input>`.** A
  wrapped upstream **module** can be rewritten between pins, and then its
  option names change wholesale: this repo's `sillytavern` input moved from a
  `services.sillytavern.*` surface (`textCompletionPresets`,
  `connectionProfiles`, `advancedFormatting`, `userSettings`,
  `declaredExtensions`) to `services.sillytavern-nixos.*` (a different surface
  entirely: `presets.*`, `settings.*`, `files.*`, pinned `extensions`/`plugins`)
  in one upstream rewrite, and every consumer of the old names broke at eval
  time. After updating the pin, list the upstream options BEFORE touching the
  local wrapper or any host config — read the upstream's `modules/options.nix`,
  or `nix eval --json .#nixosConfigurations.<host>.options.<namespace>`. The
  fix is a migration of every consumer, not a rename, and a namespace change
  can also mean the upstream now collides with (or must be separated from)
  another module's namespace.

---

## 5. `tests.nix` — Required Testing

Every module directory **must** contain a `tests.nix` that is imported by
`default.nix`.  It is acceptable for `tests.nix` to be empty for trivial
modules, but the file must exist.

### 5.1 Test Levels

| Level | Type | When required |
|-------|------|---------------|
| L0 | Nix assertions | Always. At least one `assertions` entry that guards against mis-configuration. |
| L1 | systemd / launchd probes | When the module declares a service. `ExecStartPost` health-check scripts. |
| L2 | Smoke test unit | When the module runs a daemon or exposes a port. A `Type=oneshot` unit (or activation script) that can be triggered manually. |


### 5.2 `tests.nix` Template

```nix
{ config, lib, pkgs, ... }:

let
  cfg = config.my.services.<name>;
in
{
  # ── L0: Nix assertions ────────────────────────────────────────────────────
  assertions = [
    {
      assertion = !(cfg.enable && config.some.conflictingOption);
      message = "my.services.<name> cannot be enabled alongside some.conflictingOption";
    }
  ];

  # ── L1: systemd probes (merged into the service in services.nix) ──────────
  # systemd.services.my-service.serviceConfig.ExecStartPost = …

  # ── L2: Smoke-test oneshot ───────────────────────────────────────────────
  systemd.services."my-service-smoke-test" = lib.mkIf cfg.enable {
    description = "Smoke test for my-service";
    # no wantedBy — triggered manually: systemctl start my-service-smoke-test
    serviceConfig.Type = "oneshot";
    script = ''
      echo "Running smoke test..."
      # …
    '';
  };

}
```

### 5.3 Agent Rules for Tests

* **L0 is mandatory.**  Even a simple assertion like "port must be > 1024"
  satisfies the requirement.
* **L1 is mandatory** when a systemd / launchd service is declared.
* **L2 is strongly encouraged** for any network-facing or long-running service.
* Tests **must not** break evaluation when the module is disabled
  (`cfg.enable == false`).

---

## 6. `README.md` — Human Documentation

Every module directory **must** contain a `README.md`.  It should be concise
(≤ 50 lines) and follow this outline:

```markdown
# <Module Name>

One-sentence description.

## Options

| Option | Default | Description |
|--------|---------|-------------|
| `my.services.foo.enable` | `false` | Enable foo |
| `my.services.foo.port` | `8080` | Listen port |

## Usage Example

```nix
my.services.foo = {
  enable = true;
  port = 9090;
};
```

## Notes

Any caveats, upstream links, or host-specific quirks.
```

---

## 7. `.envrc` & Development Environment

Modules **must not** directly create or modify the repository root `.envrc`.
That file is a global, human-managed concern.  However, modules that introduce
tools requiring environment variables should follow these conventions.

### 7.1 Document Required Variables

List any runtime environment variables a module expects in its `README.md`:

```markdown
## Development Environment

When working with this module locally you may need:

| Variable | Source | Purpose |
|----------|--------|---------|
| `MY_API_TOKEN` | `config.age.secrets.my-api.path` | API authentication |
```

### 7.2 Use the `secretFiles` Mechanism

If a module needs secrets available in a development shell, it should expose a
`secretFiles` stanza through the existing `direnv` module rather than bloating
`.envrc`:

```nix
# In the module's config.nix or home.nix
my.programs.direnv.secretFiles.my-module = {
  vars = {
    MY_API_TOKEN = config.age.secrets.my-api-token.path;
  };
  paths = {
    MY_KEY_PATH = config.age.secrets.my-key.path;
  };
};
```

This generates `~/.config/direnv/secrets/my-module.sh` which can be sourced
from `.envrc` or from per-directory `.envrc` files.

**Agent rule:** Never hard-code secret values or secret file paths into the
root `.envrc`.  Always route secret injection through `my.programs.direnv.secretFiles`.

### 7.3 Per-Directory `.envrc`

If a module manages a sub-project (e.g. `packages/complex-app/`) that needs its
own environment, a `.envrc` inside that directory is acceptable.  It should
still follow the same rules:

* Start with `use flake` (or `use flake ..` / `use flake ../../#devShell`) if
  a devShell is available.
* Source secrets from `~/.config/direnv/secrets/` rather than inlining them.
* Never commit plaintext secrets.

---

## 8. The `my.*` Namespace

All custom options **must** live under `my.*`.  The canonical structure is:

```text
my
├── system       # system-wide settings (timezone, locale, location, audio, bluetooth)
├── services     # daemons & background services (ollama, tailscale, ssh)
├── programs     # user-facing programs (firefox, vscode, steam)
├── tools        # utility scripts & one-shots
├── virtualisation  # docker, waydroid, qemu
└── <custom>     # extend as needed, but document in meta.nix
```

**Agent rule:** Never declare `services.foo` or `programs.bar` directly in a
module under `modules/nixos/`, `modules/darwin/`, or `modules/home/`.
Always nest under `options.my`.

### 8.1 Option Naming

* Use camelCase: `my.services.natShare.wanInterface`
* Booleans: `my.services.<name>.enable`
* Lists: plural name `my.services.<name>.extraVolumes`
* Attrsets: singular key name `my.services.<name>.restart.policy`

---

## 9. Import Topology

`default.nix` must use **explicit** imports.  No directory scanning.

```nix
# GOOD
imports = [
  ./options.nix
  ./config.nix
  ./services.nix
  ./tests.nix
];

# BAD — do not use builtins.readDir
imports = lib.mapAttrsToList (n: _: ./${n}) (builtins.readDir ./.);
```

### 9.1 Cross-Module Dependencies

If module `A` depends on options from module `B`, import `B` at the
configuration level (e.g. in `modules/nixos/common.nix`, which all hosts import)
rather than inside `A/default.nix`.  This keeps modules loosely coupled.

---

## 10. Flat-File → Directory Migration

If a module currently exists as a flat file (`modules/nixos/foo.nix`), migrate
it to a directory when any of the following become true:

1. It declares more than 5 options.
2. It contains a systemd / launchd service.
3. It mixes system-level and home-manager config.
4. It needs an assertion or test.
5. It references agenix secrets.

**Migration steps:**

1. Create `modules/nixos/foo/`.
2. Move `foo.nix` → `foo/default.nix`.
3. Extract `options`, `config`, `services`, etc. into side-cars.
4. Add `meta.nix`, `tests.nix`, `README.md`.
5. Update `default.nix` to be an import manifest only.
6. Verify `nix flake check` or `nix run` still succeeds.

---

## 11. Failure Modes (Hard Gates)

A change will be rejected if it violates any of the following.  **Legacy flat
files are grandfathered until migrated** — new modules and refactors must comply.

| Violation | Consequence |
|-----------|-------------|
| `default.nix` contains logic instead of just `imports` | Reject — split into side-cars. |
| Missing `meta.nix` | Reject — agents cannot reason about the module. |
| Missing `tests.nix` | Reject — no validation surface. |
| Missing `README.md` | Reject — humans cannot discover the module. |
| Options declared outside `my.*` (except flake-parts identity/config) | Reject — namespace violation. |
| Implicit imports (directory scanning) | Reject — must be explicit. |
| `meta.nix` drift (stale `provides` / `description`) | Reject — contract is broken. |
| Tests break evaluation when module is disabled | Reject — tests must be gated on `cfg.enable`. |
| NixOS module references `home-manager.sharedModules` directly | Reject — use host-level wiring instead. |
| Home Manager module references `config.system.*` | Reject — not safe in standalone HM. |

---

## 12. Design Philosophy

This module system optimises for **Machine-Readable Intent** and **Human
Discoverability**.  Every module should be understandable by:

1. **The Nix evaluator** — through pure, explicit imports.
2. **An agent / LLM** — through `meta.nix` and the predictable file schema.
3. **A human** — through `README.md` and clean separation of concerns.

Prefer boring, explicit code over clever Nix abstractions.  If a module feels
too large, split it.  If an option is hard to name, it probably belongs
elsewhere.

---

## 13. Self-Improvement

Follow the self-improvement protocol in `../AGENTS.md` §11: at the end of every
session, fix anything in this file that misled you, went stale, or is missing —
grounded in what actually happened this session or exists in the repo now, never
aspirational. Self-improvement is a **single in-band checkpoint** run by the
checkpoint-carrying primary agents (`build`, `researcher`): they capture grounded
run lessons and, when the target is an allow-listed guidance file (GOTCHAS.md /
opencode skill+command RUN LOGs / module `AGENT.md` RUN LOGs), apply the
append-only edit as their **own** commit through the mechanical commit-helper
(`tools/self-improve-commit.sh`), gated by evidence-existence, path allow-list,
append-only diff-shape and rate-cap checks — no `learning_*` tools, no queue, no
triage. **Direct unlogged edits to command/skill/tool files during a
self-improvement pass are not permitted**; every self-apply must go through the
helper and carries a `Self-Improve:` trailer for the audit trail
(`git log --grep="Self-Improve:"`). The RUN LOG below is historical record, not
the current mechanism.

## RUN LOG

### 2026-09-25 — §4.2: upstream.space requires loading the opencode-ensemble skill first
- Lesson: agent read `meta.nix` which declared `upstream.space = "spotify-playlist-manager"`,
  but didn't connect "space" to "use `team_spawn`" because the opencode-ensemble skill
  (which explains spaces and `team_spawn`) was never loaded. §4.2 said "spawn
  `team_spawn(...)`" but didn't say *how* to know about that command. The agent went on
  to edit the upstream repo directly with `write`/`edit` tools instead of
  `team_spawn(space="spotify-playlist-manager")`. When the user pointed this out, the
  agent then loaded the skill and found the full workflow documented there.
- Fix: §4.2 now explicitly says "load the `opencode-ensemble` skill first" when
  `upstream.space` is set. The skill is the missing link that makes "space" actionable.
  Also added this RUN LOG entry as grounded evidence.

### 2026-08-16 — §13: promotion is not human-only
- Lesson: §13 said self-improvement edits are "gated via `learning_promote`",
  which older text elsewhere framed as human-only. Promotion is now automated by
  the dedicated `learning-promoter` agent; the proposing session still never
  self-certifies.
- Fix: updated §13 to state promotion is handled by a human OR the automated
  `learning-promoter` agent (unanimous re-derived triage `agree`, isolated
  revertible branch), matching `AGENTS.md` §11.4.

### 2026-08-05 — added self-improvement protocol
- Lesson: this file had no mechanism for sessions to record guidance fixes, so
  module-structure conventions could drift unnoticed between `nix-doc-audit`
  passes.
- Fix: added §13 pointing to the root `AGENTS.md` §11 protocol and a RUN LOG for
  dated entries.

### 2026-10-19 — §4.2: re-read the upstream option surface after a pin update
- Lesson: §4.2 said to check the `upstream:` line before editing a module, but
  said nothing about the pin itself being a moving target for a wrapped
  upstream *module*. `nix flake update sillytavern` moved the input from
  `4c00ab2f` to `5ce6518`, an upstream rewrite whose module moved from
  `services.sillytavern.*` to `services.sillytavern-nixos.*` and replaced the
  whole option surface. The local wrapper and every host config that used the
  old names then failed to evaluate — a migration, not a rename.
- Fix: added the "re-read the upstream option surface after `nix flake update`"
  bullet to §4.2, naming the concrete failure mode and the two ways to list
  the upstream options before touching consumers.

### 2026-11-14 — §4.2 upstream rules no longer involve Agent Spaces
- Lesson: §4 and §4.2 required `upstream.space` and told agents to develop
  wrappers "in the space" via `team_spawn`. The ensemble plugin (and therefore
  spaces) was removed, so a meta.nix carrying `space = ...` was both
  unenforceable and misleading; tests.nix's space-registration assertions went
  with it.
- Fix: `upstream` is `repo` / `mode` / `flakeInput` only. §4.2 now says to
  implement in the upstream repo's own checkout, push, then
  `nix flake lock --update-input <flakeInput>` (or re-vendor for `vendored`).
  The per-mode table keeps the `vendored` hash-guard rule unchanged.

### 2026-12-09 — a `modules/home/*` file reaching into `modules/nixos/*` needs `../../`, and the path must resolve inside the repo root
- Lesson: sharing one bookmark schema between `modules/nixos/helium` and
  `modules/home/helium` looked like `import ../nixos/helium/bookmarks.nix` from
  the home side, which resolves to `modules/home/nixos/…`. It failed only at
  eval, from inside a copied tree:
  `error: path '/nix/store/…-source/modules/home/nixos/helium/bookmarks.nix'
  does not exist`. Home modules are evaluated from a source tree whose root is
  the repo, so the relative import must be `../../nixos/helium/…`
  (`modules/home/helium/config.nix:6`).
- Fix: count `..` from the **module directory** (`modules/home/<name>/`), not
  from `modules/home/` — `../../` is the repo's `modules/` directory. Prefer one
  plain function file imported by both sides (`bookmarks.nix`, `{ lib }: { … }`)
  over duplicating an option type across the NixOS and Home Manager modules;
  it is not a module, so neither `default.nix` imports it.

### 2026-12-09 — `packages/*` are perSystem outputs, not `pkgs.*` attributes; and `environment.etc.<name>.text` cannot carry a store path
- Lesson: a NixOS profile referring to a repo package as `pkgs.onepassword-extension`
  failed with `error: attribute 'onepassword-extension' missing`, and the earlier
  name `pkgs.1password-extension` did not even parse (`undefined variable
  'password-extension'` — an attribute name starting with a digit must be quoted
  or avoided). Nothing in §2 or §3.1 says how a module reaches `packages/`.
- Fix: repo packages live in `perSystem.packages`, so a NixOS module needs
  `flake.inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.<name>`
  (`modules/nixos/profiles/system/workstation.nix:62` binds it once as
  `selfPkgs`); name new packages without a leading digit. Related, same run:
  `environment.etc.<name>.text` rejects any string that references a store path
  (`error: the string '…' is not allowed to refer to a store path`) — put the
  generated file in `.source` and reference it by its `/etc` path instead
  (`modules/nixos/helium/config.nix:142`).

### 2026-12-11 — `theme-literals` scans comments, not just emitted config

- Lesson: the "No hex literals" rule (`modules/AGENT.md:154`) was read as
  applying to values written into config, so a new comment in
  `modules/nixos/profiles/system/workstation.nix:141` said the NTP theme colour
  was `#3e3e5f`. Smart CI's `theme-literals` suite failed
  (`no-hex-literals-outside-theme-files`, `tests/theme-literals_test.nix:92`);
  the scanner walks every `.nix` file under `modules/` and does not exclude
  comments.
- Fix: keep hex out of comments too — say "opaque dark theme colour" — or put
  the literal in a `theme.nix`/`*/theming/` file. `just nixtest` runs the suite
  locally and catches it before Smart CI.

### 2026-12-11 — `mkAppTheme` extraOptions must be the function form for palette-derived values

- Lesson: the §2.2 sketch (`modules/AGENT.md:137`) shows only
  `extraOptions = { … };` (an attrset), so a new `theme.nix` computed a
  palette-derived value in the outer `let` from `cfg.theme.palette` — but
  `palette` is an option *inside* the submodule `mkAppTheme` declares, not
  available where the option is defined. The supported shape is documented only
  in the toolkit comment (`lib/theme.nix:34`): `extraOptions` may be a function
  `{ config }: attrs` whose `config` is the submodule config.
- Fix: to derive anything from the resolved palette (this run: Helium's
  `theme.backgroundImage` wallpaper PNG at
  `modules/home/helium/theme.nix:29`), pass
  `extraOptions = { config, ... }: { <option>.default = f config.palette.<role>; }`.
  Read `lib/theme.nix:32-36` before adding app-specific theme options.
