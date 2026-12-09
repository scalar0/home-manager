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
      inherit (pkgs) lib;
      gitHooks = [
        "nix/files/git-hooks/bin/commit-msg"
        "nix/files/git-hooks/bin/pre-commit"
        "nix/files/git-hooks/bin/pre-push"
      ];
      formatStream =
        name: command: options:
        pkgs.writeShellScript "format-${name}" ''
          set -eu
          output=$(${pkgs.coreutils}/bin/mktemp)
          trap '${pkgs.coreutils}/bin/rm -f -- "$output"' EXIT
          for file; do
            ${lib.escapeShellArgs ([ command ] ++ options)} < "$file" > "$output"
            if ! ${pkgs.diffutils}/bin/cmp -s -- "$file" "$output"; then
              ${pkgs.coreutils}/bin/cat "$output" > "$file"
            fi
          done
        '';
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
      formatter.${system} = pkgs.nixfmt-tree.override {
        settings = {
          tree-root-file = "flake.nix";
          excludes = [ "nix/.pin-update.*/**" ];
          formatter = {
            shell = {
              command = lib.getExe pkgs.shfmt;
              options = [
                "--write"
                "--indent"
                "2"
              ];
              includes = [ "*.sh" ] ++ gitHooks;
            };
            just = {
              command = pkgs.writeShellScript "format-justfiles" ''
                set -eu
                for file; do
                  ${lib.getExe pkgs.just} --fmt --justfile "$file"
                done
              '';
              includes = [
                "Justfile"
                "**/Justfile"
                "*.just"
              ];
            };
            json = {
              command = formatStream "json" (lib.getExe pkgs.jq) [ "." ];
              includes = [ "*.json" ];
            };
            toml = {
              command = lib.getExe pkgs.taplo;
              options = [
                "format"
                "--config=${./.taplo.toml}"
              ];
              includes = [ "*.toml" ];
            };
            prettier = {
              command = lib.getExe pkgs.prettier;
              options = [
                "--write"
                "--config=${./.prettierrc.toml}"
                "--no-editorconfig"
              ];
              includes = [
                "*.md"
                "*.yaml"
                "*.yml"
              ];
            };
            perl = {
              command = lib.getExe pkgs.perlPackages.PerlTidy;
              options = [
                "-npro"
                "-b"
                "-bext=/"
              ];
              includes = [ "*.pl" ];
            };
            whitespace = {
              command = formatStream "whitespace" (lib.getExe' pkgs.gnused "sed") [
                "-E"
                "-e"
                "s/[[:blank:]]+$//"
                "-e"
                "$a\\"
              ];
              includes = [
                "*.jq"
                "*.gitconfig"
                ".gitignore"
                "nix/files/git/.gitcommit"
                "nix/files/git/config"
                "nix/files/ripgreprc"
                "nix/files/tmux.conf"
              ];
            };
          };
        };
      };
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
              scripts=(${lib.escapeShellArgs gitHooks})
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
