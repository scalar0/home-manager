# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{
  pkgs,
  profile,
}:
let
  agents = import ./agent-packages.nix { inherit pkgs; };
  launchers = import ./launchers.nix { inherit pkgs; };
in
with pkgs;
[
  mergiraf
  ripgrep
  fd
  ast-grep
  agents.claude
  agents.codex
  hyperfine
  xan
  git-lfs
  gh
  (
    if stdenv.hostPlatform.isLinux && !profile.wsl2 && !profile.headless then
      launchers.desktopOp
    else
      _1password-cli
  )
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
++ lib.optionals (!profile.wsl2 && !profile.headless) [
  _1password-gui
  launchers.onePasswordMcp
]
++ lib.optional profile.headless openssh
