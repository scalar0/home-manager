{
  config,
  pkgs,
  account,
  packages,
  profile,
  wsl2,
  ...
}:
let
  env = import ./env.nix { inherit config wsl2; };
in
{
  imports = [
    ./modules/shell.nix
    ./modules/git.nix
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
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
    persistent = true;
  };
  xdg.mime.enable = false;

  home.sessionVariables.RIPGREP_CONFIG_PATH = "${env.home}/.ripgreprc";
  home.file = {
    # Persist the selected profile with the generation, including across rollbacks.
    ".config/home-manager-profile".text = "${profile}\n";
    ".ripgreprc".source = ./files/ripgreprc;
    ".tmux.conf".source = ./files/tmux.conf;
    # The xan package does not ship its completion, so the build generates it.
    ".local/share/bash-completion/completions/xan".source = pkgs.runCommand "xan-bash-completion" { } ''
      ${pkgs.xan}/bin/xan completions bash > "$out"
    '';
  };
}
