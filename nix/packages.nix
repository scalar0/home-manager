# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{ pkgs }:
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
  # The Bazel VS Code extension starts Starpls from the host PATH.
  starpls
  graphviz
  tmux
  htop
  zstd
]
