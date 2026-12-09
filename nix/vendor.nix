# Executables and archives from GitHub releases.
# `just update` moves each pin in artifacts.json to the latest release.
{ pkgs }:
let
  artifacts = removeAttrs (pkgs.lib.importJSON ./artifacts.json) [ "$schema" ];
in
pkgs.lib.mapAttrs (
  name: artifact:
  let
    isArchive = pkgs.lib.hasSuffix ".tar.gz" artifact.asset;
    executable = artifact.archiveExecutable or name;
    install =
      if isArchive then
        ''
          test -x ${pkgs.lib.escapeShellArg executable}
          mkdir -p "$out/bin" "$out/libexec/${name}"
          cp -R . "$out/libexec/${name}"
          ln -s ${pkgs.lib.escapeShellArg "../libexec/${name}/${executable}"} "$out/bin/${name}"
        ''
      else
        ''
          install -Dm755 "$src" "$out/bin/${name}"
        '';
  in
  pkgs.stdenvNoCC.mkDerivation {
    pname = name;
    version = pkgs.lib.removePrefix "v" (pkgs.lib.removePrefix "rust-" artifact.tag);
    src = pkgs.fetchurl { inherit (artifact) url sha256; };
    dontUnpack = !isArchive;
    sourceRoot = ".";
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      ${install}
      runHook postInstall
    '';
  }
) artifacts
