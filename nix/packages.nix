# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{ pkgs }:
let
  aspectLauncherVersion = "2026.47.12";
in
with pkgs;
[
  mergiraf
  ripgrep
  xan
  git
  git-lfs
  gh
  _1password-cli
  nix
  jq
  codex
  rtk
  uv
  (runCommand "bazel" { } ''
    mkdir -p "$out/bin"
    ln -s ${lib.getExe bazelisk} "$out/bin/bazel"
  '')
  (runCommand "aspect-launcher-${aspectLauncherVersion}"
    {
      src = fetchurl {
        url = "https://github.com/aspect-build/aspect-cli/releases/download/v${aspectLauncherVersion}/aspect-launcher-x86_64-unknown-linux-musl";
        sha256 = "a49be533dc38314bbc9d578a9a7c537a5ec10d2a5e296ed5a909d43c4b68a237";
      };
    }
    ''
      install -Dm755 "$src" "$out/bin/aspect"
    ''
  )
  graphviz
  tmux
  htop
  zstd
]
