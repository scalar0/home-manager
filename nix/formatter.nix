{ pkgs }:
let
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
in
pkgs.nixfmt-tree.override {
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
          "--config=${../.taplo.toml}"
        ];
        includes = [ "*.toml" ];
      };
      prettier = {
        command = lib.getExe pkgs.prettier;
        options = [
          "--write"
          "--config=${../.prettierrc.toml}"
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
}
