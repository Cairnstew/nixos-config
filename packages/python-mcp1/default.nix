# =============================================================================
# python-mcp1 — flake output wrapper
# =============================================================================
# The implementation lives in ./package.nix because it is a *Python library*
# function (it takes `buildPythonPackage`, `anyio`, `pydantic`, …), not a
# top-level package. Autowiring exports `packages/<name>/default.nix` as a
# flake output and calls it with the top-level `pkgs`, where those arguments do
# not exist — before this wrapper, `nix flake check` failed with
#   Function called without required argument "anyio"
# while diagrams-mcp (which calls `python3Packages.callPackage`) was fine.
#
# Keep the implementation in package.nix and call it from the Python package
# set here, so the autowired output evaluates too.
{ python3Packages }:
python3Packages.callPackage ./package.nix { }
