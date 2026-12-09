# modules/nixos/helium/bookmarks.nix
# Shared bookmark schema + renderers for the two Helium modules.
#
# It is a plain function file, not a NixOS/Home-Manager module, so neither
# `default.nix` imports it — `modules/nixos/helium` and `modules/home/helium`
# both `import` it directly. Keeping one definition means the system policy
# channel and the per-user profile-seed channel accept exactly the same shape.
#
# Two renderers, because Helium has exactly two bookmark channels:
#
#   toManagedPolicy → the `ManagedBookmarks` Chrome Enterprise policy, written
#                     to /etc/chromium/policies/managed/helium.json. Read-only
#                     folder, present in every profile, cannot be edited or
#                     removed. Verified against Helium 0.22.7.1 (Chromium 158):
#                     the folder reports `"unmodifiable": "managed"` through
#                     `chrome.bookmarks.getTree()`.
#   toProfileJson   → the Chromium `Default/Bookmarks` file, written once into a
#                     fresh profile by the home module. Editable, user-owned,
#                     and only ever read at startup when the file is absent.
#                     Chromium does NOT verify the `checksum` field on read
#                     (tested: a deliberately wrong checksum loaded fine), so no
#                     checksum implementation is needed here.
{ lib }:
let
  inherit (lib) mkOption types;

  # A bookmark is a URL leaf (`url` set) or a folder (`children` set); exactly
  # one of the two, which `tests.nix` in both modules asserts.
  node = types.submodule {
    options = {
      name = mkOption {
        type = types.str;
        description = "Bookmark or folder title.";
      };

      url = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "https://nixos.org/";
        description = "Target URL. Leave `null` to make this a folder.";
      };

      children = mkOption {
        type = types.listOf node;
        default = [ ];
        description = "Nested entries. Empty for a URL bookmark.";
      };
    };
  };

  # ── ManagedBookmarks policy ──────────────────────────────────────────────
  # Shape: [{ toplevel_name = "…"; } { name; url; } { name; children = […]; }]
  toManagedPolicy = folder: bookmarks: [ { toplevel_name = folder; } ] ++ map managedNode bookmarks;

  managedNode =
    b:
    if b.url != null then
      { inherit (b) name url; }
    else
      {
        inherit (b) name;
        children = map managedNode b.children;
      };

  # ── Default/Bookmarks profile file ───────────────────────────────────────
  # Chromium's file format: three permanent root folders plus per-node `id` and
  # `guid`. Ids are assigned depth-first from 4 (1-3 are the roots); GUIDs are
  # derived from the id so the output is deterministic and needs no RNG.
  epoch = "13300000000000000"; # 2022-06-18T00:00:00Z, µs since 1601.
  checksum = "00000000000000000000000000000000"; # never verified on read.
  guidFor = id: "00000000-0000-4000-8000-${lib.fixedWidthString 12 "0" (toString id)}";

  # Returns { next; json; } so siblings keep counting after a subtree.
  assign =
    startId: b:
    if b.url != null then
      {
        next = startId + 1;
        json = {
          id = toString startId;
          inherit (b) name url;
          type = "url";
          date_added = epoch;
          guid = guidFor startId;
        };
      }
    else
      let
        step = acc: child: let r = assign acc.next child; in { next = r.next; items = acc.items ++ [ r.json ]; };
        folded = lib.foldl' step { next = startId + 1; items = [ ]; } b.children;
      in
      {
        next = folded.next;
        json = {
          id = toString startId;
          inherit (b) name;
          type = "folder";
          children = folded.items;
          date_added = epoch;
          date_modified = epoch;
          guid = guidFor startId;
        };
      };

  rootFolder = id: name: children: {
    inherit children name;
    id = toString id;
    type = "folder";
    date_added = epoch;
    date_modified = epoch;
    guid = guidFor id;
  };

  toProfileJson =
    bookmarks:
    let
      step = acc: b: let r = assign acc.next b; in { next = r.next; items = acc.items ++ [ r.json ]; };
      folded = lib.foldl' step { next = 4; items = [ ]; } bookmarks;
    in
    {
      version = 1;
      inherit checksum;
      roots = {
        bookmark_bar = rootFolder 1 "Bookmarks bar" folded.items;
        other = rootFolder 2 "Other bookmarks" [ ];
        synced = rootFolder 3 "Mobile bookmarks" [ ];
      };
    };

  # Flattened nodes, for assertions.
  flatten = bookmarks: lib.concatMap (b: [ b ] ++ flatten b.children) bookmarks;

  # Every node must be exactly one of URL leaf / folder.
  isWellFormed = bookmarks: lib.all (b: (b.url != null) != (b.children != [ ])) (flatten bookmarks);
in
{
  type = types.listOf node;
  inherit toManagedPolicy toProfileJson flatten isWellFormed;
}
