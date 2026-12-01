{
  description = "Ubuntu WSL development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, home-manager, ... }:
    let
      system = "x86_64-linux";
      profile = builtins.fromJSON (builtins.readFile ./nix/profile.json);
      # The account comes from the environment, so one configuration fits any WSL user.
      # This needs --impure. Pure evaluation, for example `nix flake check`, gets an empty
      # environment and uses a placeholder account.
      account = rec {
        username = let user = builtins.getEnv "USER"; in if user == "" then "user" else user;
        homeDirectory = let dir = builtins.getEnv "HOME"; in if dir == "" then "/home/${username}" else dir;
      };
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg:
          builtins.elem (nixpkgs.lib.getName pkg) [ "1password-cli" ];
      };
      vendor = import ./nix/vendor.nix { inherit pkgs; };
      home = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = {
          inherit account profile;
          packages = import ./nix/packages.nix { inherit pkgs vendor; };
        };
        modules = [ ./nix/home.nix ];
      };
    in {
      homeConfigurations.${account.username} = home;
      # The locked Home Manager CLI for the first switch: nix run .#home-manager -- switch --impure --flake .
      packages.${system}.home-manager = home-manager.packages.${system}.default;
      checks.${system}.home = home.activationPackage;
    };
}
