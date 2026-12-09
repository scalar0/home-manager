{ pkgs, homeManager }:
let
  inherit (pkgs) lib;
  app =
    {
      name,
      description,
      runtimeInputs ? [ ],
      acceptsArguments ? false,
      text,
    }:
    {
      type = "app";
      meta = { inherit description; };
      program = lib.getExe (
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [ pkgs.nix ] ++ runtimeInputs;
          text =
            lib.optionalString (!acceptsArguments) ''
              if (( $# )); then
                printf 'Run nix run .#${name} with no arguments.\n' >&2
                exit 2
              fi
            ''
            + ''
              while [[ ! -f flake.nix || ! -f nix/artifacts.json ]]; do
                if [[ $PWD == / ]]; then
                  printf 'Run this command from the Home Manager checkout.\n' >&2
                  exit 1
                fi
                cd ..
              done
              export NIX_CONFIG="''${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
            ''
            + text;
        }
      );
    };
in
{
  switch = app {
    name = "switch";
    description = "Apply Home Manager for the current account";
    runtimeInputs = [ homeManager ];
    acceptsArguments = true;
    text = ''
      export HM_UPGRADE=0
      if [[ ''${1-} == --upgrade ]]; then
        export HM_UPGRADE=1
        shift
      fi
      exec home-manager switch -b pre-hm --impure --flake . "$@"
    '';
  };

  update-artifacts = app {
    name = "update-artifacts";
    description = "Verify downloads and update the release pins";
    runtimeInputs = with pkgs; [
      coreutils
      cosign
      curl
      diffutils
      gnutar
      jq
      util-linux
    ];
    text = builtins.readFile ./scripts/update-artifacts.sh;
  };

  update = app {
    name = "update";
    description = "Update the flake inputs and verified release pins";
    text = ''
      nix flake update
      exec nix run .#update-artifacts
    '';
  };

  upgrade = app {
    name = "upgrade";
    description = "Update the pins, apply Home Manager, and upgrade the installed tools";
    text = ''
      nix run .#update
      exec nix run .#switch -- --upgrade
    '';
  };
}
