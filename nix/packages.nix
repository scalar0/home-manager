# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{
  pkgs,
  windowsIntegration,
  headless,
}:
let
  agents = import ./agent-packages.nix { inherit pkgs; };
  launchers = import ./launchers.nix { inherit pkgs; };
in
with pkgs;
(import ./tools.nix { inherit pkgs; })
++ [
  agents.claude
  agents.codex
  git
  git-lfs
  gh
  _1password-cli
  nix
]
++ lib.optional windowsIntegration launchers.onePasswordMcp
++ lib.optional headless openssh
