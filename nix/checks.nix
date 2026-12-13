{
  pkgs,
  src,
  activationPackage,
}:
{
  home = activationPackage;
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
        cd ${src}
        find . -name "*.nix" -exec nixfmt --check {} +
        statix check .
        deadnix --fail .
        shellcheck --shell bash --severity error ${activationPackage}/activate
        toml2json nix/files/codex/config.toml >/dev/null
        jq -se 'length == 1 and (.[0] | type) == "object"' nix/files/claude/settings.json >/dev/null
        touch "$out"
      '';
}
