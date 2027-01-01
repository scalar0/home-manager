# Shared CLI tools by command name. Keep account settings, credentials and agent CLIs in the host profiles.
# The portable bundle exposes only these commands. Host profiles install the full packages.
{ pkgs }:
let
  launchers = import ./launchers.nix { inherit pkgs; };
in
{
  inherit (launchers) aspect bazel;
  inherit (pkgs)
    ast-grep
    fd
    htop
    hyperfine
    jq
    mergiraf
    rtk
    tmux
    uv
    xan
    zstd
    ;
  dot = pkgs.graphviz;
  rg = pkgs.ripgrep;
}
