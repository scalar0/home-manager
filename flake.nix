{
  description = "Ubuntu WSL development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      ...
    }:
    let
      system = "x86_64-linux";
      checkoutPath = ".config/home-manager";
      # Pure checks use a placeholder account because getEnv returns empty strings.
      account = rec {
        username =
          let
            user = builtins.getEnv "USER";
          in
          if user == "" then "user" else user;
        homeDirectory =
          let
            dir = builtins.getEnv "HOME";
          in
          if dir == "" then "/home/${username}" else dir;
        checkout = "${homeDirectory}/${checkoutPath}";
      };
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [ "1password-cli" ];
      };
      home = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = {
          inherit account;
          packages = import ./nix/packages.nix { inherit pkgs; };
        };
        modules = [ ./nix/home.nix ];
      };
    in
    {
      homeConfigurations.${account.username} = home;
      packages.${system}.home-manager = home-manager.packages.${system}.default;
      apps.${system} = import ./nix/apps.nix {
        inherit checkoutPath pkgs;
        homeManager = home-manager.packages.${system}.default;
      };
      formatter.${system} = import ./nix/formatter.nix { inherit pkgs; };
      checks.${system} = import ./nix/checks.nix {
        inherit pkgs;
        inherit (home) activationPackage;
        inherit (account) homeDirectory;
        src = self;
      };
    };
}
