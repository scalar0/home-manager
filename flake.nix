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
      homes = lib.mapAttrs (
        _: profile:
        home-manager.lib.homeManagerConfiguration {
          pkgs = packagesFor.${profile.system};
          extraSpecialArgs = { inherit profile; };
          modules = [ ./nix/home.nix ] ++ lib.optional profile.wsl2 ./nix/modules/wsl2.nix;
        }
      ) (lib.mergeAttrsList (map profilesFor systems));
      portablePkgs = packagesFor.x86_64-linux;
      portableTools = import ./nix/tools.nix { pkgs = portablePkgs; };
      sharedTools = portablePkgs.buildEnv {
        name = "shared-tools";
        paths = lib.attrValues portableTools;
        pathsToLink = [ "/bin" ];
      };
      portable =
        portablePkgs.runCommand "portable"
          {
            nativeBuildInputs = [ portablePkgs.patchelf ];
            bundle = sharedTools;
            tools = lib.attrNames portableTools;
          }
          ''
            bash ${./nix/portable.sh}
            cp ${./nix/files/ripgreprc} "$out/ripgreprc"
            cp ${./nix/files/tmux.conf} "$out/tmux.conf"
          '';
      apps = forEachSystem (
        system:
        import ./nix/apps.nix {
          pkgs = packagesFor.${system};
          profiles = builtins.attrNames (profilesFor system);
        }
      );
    in
    {
      inherit apps;
      homeConfigurations = homes;
      packages = forEachSystem (
        system:
        {
          home-manager = home-manager.packages.${system}.default;
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          inherit portable;
        }
      );
      formatter = lib.mapAttrs (_: pkgs: import ./nix/formatter.nix { inherit pkgs; }) packagesFor;
      checks = forEachSystem (
        system:
        let
          # Keep the existing supply-chain scanner on the WSL2 generation.
          home = homes."${system}-wsl2" or homes.${system};
        in
        import ./nix/checks.nix {
          pkgs = packagesFor.${system};
          inherit (home) activationPackage;
          inherit (home.config.home) homeDirectory username;
          formatter = self.formatter.${system};
          nativeHome = homes.${system}.activationPackage;
          apps = apps.${system};
          headlessHomes = lib.mapAttrs (name: _: homes.${name}.activationPackage) (
            lib.filterAttrs (_: profile: profile.headless) (profilesFor system)
          );
          src = self;
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          portable = portablePkgs.runCommand "check-portable" { } ''
            bash ${./nix/tests/portable-tools.sh} ${portable}/bin ${lib.escapeShellArgs (lib.attrNames portableTools)}
            touch "$out"
          '';
        }
      );
    };
}
