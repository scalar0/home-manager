{ pkgs }:
let
  inherit (pkgs)
    bazelisk
    fetchurl
    lib
    runCommand
    ;
  inherit (pkgs.stdenv) hostPlatform;
  # Name of this system in the Aspect and Codex releases.
  releaseTarget = "${hostPlatform.parsed.cpu.name}-${
    if hostPlatform.isDarwin then "apple-darwin" else "unknown-linux-musl"
  }";
  aspectHashes = {
    aarch64-apple-darwin = "d395dd7ccaeeb77bff93f56b92cfb579211478d35295f37af50da8614bdfe422";
    aarch64-unknown-linux-musl = "8d79895d8e3066c173324b7288d3839f842ceead766393ae559ed3e6d549d8b7";
    x86_64-unknown-linux-musl = "a49be533dc38314bbc9d578a9a7c537a5ec10d2a5e296ed5a909d43c4b68a237";
  };
  aspectLauncherVersion = "2026.47.12";
in
{
  inherit releaseTarget;
  onePasswordMcp = pkgs.writeShellScriptBin "1password-mcp" ''
    exec 1password-mcp.exe "$@"
  '';
  bazel = runCommand "bazel" { } ''
    mkdir -p "$out/bin"
    ln -s ${lib.getExe bazelisk} "$out/bin/bazel"
  '';
  aspect =
    runCommand "aspect-launcher-${aspectLauncherVersion}"
      {
        src = fetchurl {
          url = "https://github.com/aspect-build/aspect-cli/releases/download/v${aspectLauncherVersion}/aspect-launcher-${releaseTarget}";
          sha256 = aspectHashes.${releaseTarget};
        };
      }
      ''
        install -Dm755 "$src" "$out/bin/aspect"
      '';
}
