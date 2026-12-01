# The base configuration. Each file in ./modules owns one area of the environment.
{
  config,
  pkgs,
  lib,
  account,
  packages,
  ...
}:
let
  env = import ./env.nix { inherit config pkgs lib; };
in
{
  imports = [
    ./modules/shell.nix
    ./modules/git.nix
    ./modules/windows.nix
    ./modules/rust.nix
    ./modules/python.nix
    ./modules/node.nix
    ./modules/agents.nix
  ];
  _module.args.env = env;

  home.username = account.username;
  home.homeDirectory = account.homeDirectory;
  home.stateVersion = "26.05";
  home.packages = packages;
  programs.home-manager.enable = true;
  nix.package = pkgs.nix;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # A systemd user timer deletes the profile generations older than 30 days, Home Manager
  # generations included. Then it deletes the store paths that nothing uses.
  # A persistent timer runs a missed collection when the WSL instance starts again.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
    persistent = true;
  };
  xdg.mime.enable = false;

  home.sessionVariables.RIPGREP_CONFIG_PATH = "${env.home}/.ripgreprc";
  home.file = {
    ".ripgreprc".source = ./files/ripgreprc;
    ".tmux.conf".source = ./files/tmux.conf;
    # bash-completion loads user completions from this directory.
    # The xan package does not ship its completion, so the build generates it.
    ".local/share/bash-completion/completions/xan".source = pkgs.runCommand "xan-bash-completion" { } ''
      ${pkgs.xan}/bin/xan completions bash > "$out"
    '';
  };

  home.activation.buildTemporaryDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${env.tmp}
    run chmod 700 ${env.tmp}
  '';
}
