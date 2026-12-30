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

      # Pure checks use a placeholder account because getEnv returns empty strings.
      fromEnv =
        key: fallback:
        let
          value = builtins.getEnv key;
        in
        if value == "" then fallback else value;
      profilesFor =
        system:
        let
          variants = name: wsl2: {
            ${name} = {
              inherit system wsl2;
              headless = false;
            };
            "${name}-headless" = {
              inherit system wsl2;
              headless = true;
            };
          };
        in
        variants system false
        // lib.optionalAttrs (lib.elem system linux) (variants "${system}-wsl2" true)
        // lib.optionalAttrs (system == "x86_64-linux") {
          x86_64-linux-cloud = {
            inherit system;
            headless = true;
            wsl2 = false;
          };
        };
      mkHome =
        profile:
        {
          system,
          wsl2,
          headless,
        }:
        let
          pkgs = packagesFor.${system};
          homeRoot = if pkgs.stdenv.hostPlatform.isDarwin then "/Users" else "/home";
          windowsIntegration = wsl2 && !headless;
          cloud = profile == "x86_64-linux-cloud";
          account =
            if cloud then
              {
                username = "dev";
                homeDirectory = "/home/dev";
                checkout = "/home/dev/.config/home-manager";
              }
            else
              rec {
                username = fromEnv "USER" "user";
                homeDirectory = fromEnv "HOME" "${homeRoot}/${username}";
                checkout = fromEnv "HM_CHECKOUT" "${homeDirectory}/.config/home-manager";
              };
        in
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = {
            inherit
              account
              cloud
              profile
              wsl2
              headless
              windowsIntegration
              ;
            packages = import ./nix/packages.nix { inherit pkgs windowsIntegration headless; };
          };
          modules = [ ./nix/home.nix ] ++ lib.optional wsl2 ./nix/modules/wsl2.nix;
        };
      homes = lib.mapAttrs mkHome (lib.mergeAttrsList (map profilesFor systems));
      cloudPkgs = packagesFor.x86_64-linux;
      codexCloud = cloudPkgs.buildEnv {
        name = "codex-cloud";
        paths = import ./nix/tools.nix { pkgs = cloudPkgs; };
        pathsToLink = [ "/bin" ];
      };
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
          codex-cloud = codexCloud;
          codex-cloud-portable =
            cloudPkgs.runCommand "codex-cloud-portable"
              {
                nativeBuildInputs = [ cloudPkgs.patchelf ];
                bundle = codexCloud;
              }
              ''
                bash ${./nix/portable.sh}
                cp ${./nix/files/ripgreprc} "$out/ripgreprc"
                cp ${./nix/files/tmux.conf} "$out/tmux.conf"
              '';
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
        // lib.optionalAttrs (system == "x86_64-linux") {
          codex-cloud = cloudPkgs.runCommand "check-codex-cloud" { } ''
            bin=${codexCloud}/bin
            bash ${./nix/tests/codex-cloud.sh} "$bin"
            touch "$out"
          '';
        }
      );
    };
}
