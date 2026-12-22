# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{ pkgs, wsl2 }:
let
  launchers = import ./launchers.nix { inherit pkgs; };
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
  rtk
  uv
  launchers.bazel
  launchers.aspect
  graphviz
  tmux
  htop
  zstd
]
++ lib.optional wsl2 launchers.onePasswordMcp
