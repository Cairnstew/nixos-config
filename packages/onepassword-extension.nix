# packages/onepassword-extension.nix
# The 1Password browser extension as a pinned CRX.
#
# Why a pinned CRX and not the Web Store: Helium's extension updater requests
# `https://clients2.google.com/service/update2/crx` **without** `prodversion`,
# and the store answers `<updatecheck status="noupdate"/>` — so a Web Store
# force-install policy silently installs nothing (GOTCHAS.md). A CRX in the
# store, served to Chromium through a `file://` update manifest, installs and
# keeps the store extension ID, which is what 1Password's native messaging host
# is allow-listed against.
#
# Bump procedure (no automation — the CRX is a fixed-output derivation):
#   1. nix store prefetch-file --json \
#        "https://clients2.google.com/service/update2/crx?response=redirect&prodversion=<chromium>&acceptformat=crx2,crx3&x=id%3Daeblfdkhhhdcdjpifhhbdiojplfjncoa%26uc"
#   2. put the reported `hash` below and the CRX's manifest version in `version`
#      (`unzip -p <crx> manifest.json` after stripping the 1322-byte CRX3
#      header, or read the `version` the update manifest serves).
{ fetchurl }:
fetchurl {
  pname = "1password-extension";
  version = "8.12.48.25";

  # `response=redirect` makes the store hand back the CRX itself. `prodversion`
  # only selects the MV3 variant to serve; it is not tied to the local build.
  url = "https://clients2.google.com/service/update2/crx?response=redirect&prodversion=158.0.8127.107&acceptformat=crx2,crx3&x=id%3Daeblfdkhhhdcdjpifhhbdiojplfjncoa%26uc";
  hash = "sha256-1BAO47aKhfCosxqQlDxB6ep2oHOSnHvUpGZGAkKpbmU=";

  # Read by my.programs.helium.pinnedExtensions to build the update manifest.
  passthru.id = "aeblfdkhhhdcdjpifhhbdiojplfjncoa";

  meta = {
    description = "1Password browser extension (pinned CRX for Helium)";
    homepage = "https://1password.com/downloads/browser-extension/";
    license = {
      fullName = "1Password proprietary licence";
      free = false;
    };
  };
}
