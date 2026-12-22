# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{
  pkgs,
  windowsIntegration,
  headless,
}:
let
  launchers = import ./launchers.nix { inherit pkgs; };
in
with pkgs;
[
  mergiraf
  ripgrep
  fd
  ast-grep
  hyperfine
  codex
  claude-code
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
++ lib.optional windowsIntegration launchers.onePasswordMcp
++ lib.optional headless openssh
