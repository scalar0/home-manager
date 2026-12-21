{
  pkgs,
  src,
  activationPackage,
  homeDirectory,
}:
{
  home = activationPackage;
  # Home Manager's part of the activation script has ShellCheck warnings, so only errors fail.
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
        cd ${src}
        find . -name "*.nix" -exec nixfmt --check {} +
        statix check .
        deadnix --fail .
        shellcheck --shell bash --severity error ${activationPackage}/activate
        toml2json nix/files/codex/config.toml >/dev/null
        jq -se 'length == 1 and (.[0] | type) == "object"' nix/files/claude/settings.json >/dev/null
        touch "$out"
      '';
  shell-path = pkgs.runCommand "shell-path" { nativeBuildInputs = [ pkgs.bashInteractive ]; } ''
    bash ${./tests/shell-path.sh} ${activationPackage}/home-files/.bashrc ${homeDirectory}/.nix-profile/bin
    touch "$out"
  '';
  ensure-link = pkgs.runCommand "ensure-link" { } ''
    bash ${./tests/ensure-link.sh} ${./files/ensure-link.sh}
    touch "$out"
  '';
  split-patched-findings =
    pkgs.runCommand "split-patched-findings" { nativeBuildInputs = [ pkgs.jq ]; }
      ''
        bash ${./tests/split-patched-findings.sh} ${../.github/scripts/split-patched-findings.jq}
        touch "$out"
      '';
}
