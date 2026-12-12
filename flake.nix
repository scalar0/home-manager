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
      inherit (pkgs) lib;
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
      formatter.${system} = pkgs.nixfmt-tree.override {
        settings = {
          tree-root-file = "flake.nix";
          formatter = {
            shell = {
              command = lib.getExe pkgs.shfmt;
              options = [
                "--write"
                "--indent"
                "2"
              ];
              includes = [ "*.sh" ];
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
        # Check the generated activation script for ShellCheck errors.
        # Home Manager's part of the script also has warnings.
        lint =
          pkgs.runCommand "lint"
            {
              nativeBuildInputs = with pkgs; [
                findutils
                nixfmt
                statix
                deadnix
                shellcheck
                remarshal
                jq
              ];
            }
            ''
              cd ${self}
              find . -name "*.nix" -exec nixfmt --check {} +
              statix check .
              deadnix --fail .
              shellcheck --shell bash --severity error ${home.activationPackage}/activate
              toml2json nix/files/codex/config.toml >/dev/null
              jq -se 'length == 1 and (.[0] | type) == "object"' nix/files/claude/settings.json >/dev/null
              touch "$out"
            '';
      };
    };
}
