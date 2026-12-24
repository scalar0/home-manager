# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{
  pkgs,
  profile,
  vcs,
}:
let
  agents = import ./agent-packages.nix { inherit pkgs; };
  launchers = import ./launchers.nix { inherit pkgs; };
  cli =
    if pkgs.stdenv.hostPlatform.isLinux && !profile.wsl2 && !profile.headless then
      launchers.desktopOp
    else
      pkgs._1password-cli;
  github = import ./gh.nix {
    inherit pkgs vcs;
    op = if profile.windowsIntegration then "op.exe" else "${cli}/bin/op";
  };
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
  (if vcs.enable then github else gh)
  cli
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
