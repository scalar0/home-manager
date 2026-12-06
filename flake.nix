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
      profile = builtins.fromJSON (builtins.readFile ./nix/profile.json);
      # The account comes from the environment, so one configuration fits any WSL user.
      # This needs --impure. Pure evaluation, for example `nix flake check`, gets an empty
      # environment and uses a placeholder account.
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
      };
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [ "1password-cli" ];
      };
      vendor = import ./nix/vendor.nix { inherit pkgs; };
      home = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = {
          inherit account profile vendor;
          packages = import ./nix/packages.nix { inherit pkgs vendor; };
        };
        modules = [ ./nix/home.nix ];
      };
    in
    {
      homeConfigurations.${account.username} = home;
      # The locked Home Manager CLI for the first switch. See README.md, step 6.
      packages.${system}.home-manager = home-manager.packages.${system}.default;
      # `nix fmt` formats the Nix files.
      formatter.${system} = pkgs.nixfmt-tree;
      checks.${system} = {
        home = home.activationPackage;
        # Format, lint, and dead-code checks for the Nix files. Lint and format checks for the shell scripts
        # and the Justfiles. ShellCheck reads the generated activation script at the error level only,
        # because Home Manager's own part of that script has warnings.
        lint =
          pkgs.runCommand "lint"
            {
              nativeBuildInputs = with pkgs; [
                findutils
                nixfmt
                statix
                deadnix
                shellcheck
                shfmt
                just
              ];
            }
            ''
              cd ${self}
              scripts=(nix/files/git-hooks/bin/{commit-msg,pre-commit,pre-push})
              find . -name "*.nix" -exec nixfmt --check {} +
              statix check .
              deadnix --fail .
              shellcheck "''${scripts[@]}"
              shfmt --diff --indent 2 "''${scripts[@]}"
              shellcheck --shell bash --severity error ${home.activationPackage}/activate
              for justfile in Justfile nix/files/git-hooks/Justfile nix/files/git-hooks/dispatcher/Justfile; do
                just --fmt --check --justfile "$justfile"
              done
              touch "$out"
            '';
      };
    };
}
