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
          config.allowUnfreePredicate =
            pkg:
            builtins.elem (lib.getName pkg) [
              "1password"
              "1password-cli"
              "claude-code"
            ];
        }
      );

      profilesFor =
        system:
        let
          variant =
            { wsl2, headless }:
            let
              name = system + lib.optionalString wsl2 "-wsl2" + lib.optionalString headless "-headless";
            in
            lib.nameValuePair name {
              inherit
                name
                system
                wsl2
                headless
                ;
              windowsIntegration = wsl2 && !headless;
            };
        in
        builtins.listToAttrs (
          lib.mapCartesianProduct variant {
            wsl2 = [ false ] ++ lib.optional (lib.elem system linux) true;
            headless = [
              false
              true
            ];
          }
        );
      vcs = import ./nix/vcs.nix { inherit lib; };
      testVcs = import ./nix/tests/vcs.nix { inherit lib; };
      mkHome =
        profile: accounts:
        home-manager.lib.homeManagerConfiguration {
          pkgs = packagesFor.${profile.system};
          extraSpecialArgs = {
            inherit profile;
            vcs = accounts;
          };
          modules = [ ./nix/home.nix ] ++ lib.optional profile.wsl2 ./nix/modules/wsl2.nix;
        };
      homes = lib.mapAttrs (_: profile: mkHome profile vcs) (
        lib.mergeAttrsList (map profilesFor systems)
      );
      apps = forEachSystem (
        system:
        import ./nix/apps.nix {
          pkgs = packagesFor.${system};
          inherit vcs;
          profiles = builtins.attrNames (profilesFor system);
        }
      );
    in
    {
      inherit apps;
      homeConfigurations = homes;
      packages = forEachSystem (system: {
        home-manager = home-manager.packages.${system}.default;
      });
      formatter = lib.mapAttrs (_: pkgs: import ./nix/formatter.nix { inherit pkgs; }) packagesFor;
      checks = forEachSystem (
        system:
        let
          # Keep the existing supply-chain scanner on the WSL2 generation.
          home = homes."${system}-wsl2" or homes.${system};
        in
        import ./nix/checks.nix {
          pkgs = packagesFor.${system};
          inherit vcs testVcs;
          testGit = (mkHome (profilesFor system).${system} testVcs).config.xdg.configFile."git/config".source;
          inherit (home) activationPackage;
          inherit (home.config.home) homeDirectory;
          nativeHome = homes.${system}.activationPackage;
          apps = apps.${system};
          headlessHomes = lib.mapAttrs (name: _: homes.${name}.activationPackage) (
            lib.filterAttrs (_: profile: profile.headless) (profilesFor system)
          );
          src = self;
        }
        // lib.optionalAttrs (lib.elem system linux) {
          native = homes.${system}.activationPackage;
        }
      );
    };
}
