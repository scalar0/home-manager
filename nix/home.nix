{
  config,
  pkgs,
  profile,
  vcs,
  ...
}:
let
  # Pure profile checks use a placeholder account.
  homeRoot = if pkgs.stdenv.hostPlatform.isDarwin then "/Users" else "/home";
  user = builtins.getEnv "USER";
  home = builtins.getEnv "HOME";
in
{
  imports = [
    ./modules/shell.nix
    ./modules/git.nix
    ./modules/agents.nix
  ];

  home.username = if user == "" then "user" else user;
  home.homeDirectory = if home == "" then "${homeRoot}/${config.home.username}" else home;
  home.stateVersion = "26.05";
  home.packages = import ./packages.nix { inherit pkgs profile vcs; };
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

  home.sessionVariables.RIPGREP_CONFIG_PATH = "${config.home.homeDirectory}/.ripgreprc";
  home.file = {
    # Persist the selected profile with the generation, including across rollbacks.
    ".config/home-manager-profile".text = "${profile.name}\n";
    ".ripgreprc".source = ./files/ripgreprc;
    ".tmux.conf".source = ./files/tmux.conf;
    # The xan package does not ship its completion, so the build generates it.
    ".local/share/bash-completion/completions/xan".source = pkgs.runCommand "xan-bash-completion" { } ''
      ${pkgs.xan}/bin/xan completions bash > "$out"
    '';
  };
}
