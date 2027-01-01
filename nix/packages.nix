# Packages for host maintenance and standalone tasks. Each project supplies its development tools.
{
  pkgs,
  profile,
}:
let
  launchers = import ./launchers.nix { inherit pkgs; };
  agents = import ./agent-packages.nix {
    inherit pkgs;
    inherit (launchers) releaseTarget;
  };
in
with pkgs;
builtins.attrValues (import ./tools.nix { inherit pkgs; })
++ [
  agents.claude
  agents.codex
  git-lfs
  gh
  _1password-cli
  nix
]
++ lib.optional profile.windowsIntegration launchers.onePasswordMcp
++ lib.optional profile.headless openssh
