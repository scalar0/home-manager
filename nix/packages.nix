# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{ pkgs }:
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
  launchers.onePasswordMcp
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
