# Single-binary GitHub release assets that Nixpkgs and cargo cannot provide.
# `just update` moves each pin in artifacts.json to the latest release.
{ pkgs }:
let
  artifacts = removeAttrs (pkgs.lib.importJSON ./artifacts.json) [ "$schema" ];
in
pkgs.lib.mapAttrs (
  name: artifact:
  pkgs.stdenvNoCC.mkDerivation {
    pname = name;
    version = pkgs.lib.removePrefix "v" artifact.tag;
    src = pkgs.fetchurl { inherit (artifact) url sha256; };
    dontUnpack = true;
    dontFixup = true;
    installPhase = ''
      install -Dm755 "$src" "$out/bin/${name}"
    '';
  }
) artifacts
