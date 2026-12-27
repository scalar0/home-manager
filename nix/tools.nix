# Shared CLI tools. Keep account settings, credentials and agent CLIs in the host profiles.
{ pkgs }:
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
  xan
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
