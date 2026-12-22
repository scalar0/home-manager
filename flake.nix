{
  description = "Home Manager for Linux, macOS and WSL2";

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
      inherit (nixpkgs) lib;
      linux = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      systems = linux ++ [ "aarch64-darwin" ];
      forEachSystem = lib.genAttrs systems;
      packagesFor = forEachSystem (
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfreePredicate = pkg: lib.getName pkg == "1password-cli";
        }
      );

      # Pure checks use a placeholder account because getEnv returns empty strings.
      fromEnv =
        key: fallback:
        let
          value = builtins.getEnv key;
        in
        if value == "" then fallback else value;
      mkHome =
        system: wsl2:
        let
          pkgs = packagesFor.${system};
          homeRoot = if pkgs.stdenv.hostPlatform.isDarwin then "/Users" else "/home";
          account = rec {
            username = fromEnv "USER" "user";
            homeDirectory = fromEnv "HOME" "${homeRoot}/${username}";
            checkout = fromEnv "HM_CHECKOUT" "${homeDirectory}/.config/home-manager";
          };
        in
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = {
            inherit account wsl2;
            packages = import ./nix/packages.nix { inherit pkgs wsl2; };
          };
          modules = [ ./nix/home.nix ] ++ lib.optional wsl2 ./nix/modules/wsl2.nix;
        };
      homes = forEachSystem (system: mkHome system false);
      wslHomes = lib.genAttrs linux (system: mkHome system true);
    in
    {
      homeConfigurations = homes // lib.mapAttrs' (system: lib.nameValuePair "${system}-wsl2") wslHomes;
      packages = forEachSystem (system: {
        home-manager = home-manager.packages.${system}.default;
      });
      apps = lib.mapAttrs (_: pkgs: import ./nix/apps.nix { inherit pkgs; }) packagesFor;
      formatter = lib.mapAttrs (_: pkgs: import ./nix/formatter.nix { inherit pkgs; }) packagesFor;
      checks = forEachSystem (
        system:
        let
          # Keep the existing supply-chain scanner on the WSL2 generation.
          home = wslHomes.${system} or homes.${system};
        in
        import ./nix/checks.nix {
          pkgs = packagesFor.${system};
          inherit (home) activationPackage;
          inherit (home.config.home) homeDirectory;
          nativeHome = homes.${system}.activationPackage;
          src = self;
        }
        // lib.optionalAttrs (wslHomes ? ${system}) {
          native = homes.${system}.activationPackage;
        }
      );
    };
}
