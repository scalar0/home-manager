{
  pkgs,
  profiles,
  vcs,
}:
let
  inherit (pkgs) lib;
  public = pkgs.writeText "vcs.json" (builtins.toJSON (vcs.public // { inherit (vcs) enable; }));
  launchers = import ./launchers.nix { inherit pkgs; };
  app = name: description: text: {
    type = "app";
    meta = { inherit description; };
    program = lib.getExe (
      pkgs.writeShellApplication {
        inherit name;
        runtimeInputs = lib.optionals (name == "update") [
          pkgs.curl
          pkgs.jq
          pkgs.coreutils
        ];
        text = ''
          if [[ ! -f flake.nix || ! -f nix/home.nix ]]; then
            echo "Run nix run .#${name} from the Home Manager checkout." >&2
            exit 2
          fi
          export HM_CHECKOUT=$PWD
        ''
        + text;
      }
    );
  };

  # Read data, never shell code, from the profile managed by the last activation.
  selectProfile = ''
    if [[ -z $profile && -f $HOME/.config/home-manager-profile ]]; then
      profile=$(<"$HOME/.config/home-manager-profile")
    fi
    case "$profile" in
      ${lib.concatStringsSep "|" profiles}) ;;
      *)
        echo "Select a profile with nix run .#switch -- --profile NAME." >&2
        echo "Available profiles: ${lib.concatStringsSep ", " profiles}" >&2
        exit 2
        ;;
    esac
  '';
in
{
  switch = app "switch" "Activate the selected Home Manager profile" (
    ''
      profile=
      while (( $# )); do
        case $1 in
          --profile)
            if [[ -z ''${2-} ]]; then
              echo "Missing name after --profile." >&2
              exit 2
            fi
            profile=$2
            shift 2
            ;;
          --upgrade)
            echo "Use nix run .#upgrade -- --agents to refresh and apply just the agent pins." >&2
            exit 2
            ;;
          *) break ;;
        esac
      done
    ''
    + selectProfile
    + ''
      unset HM_WINDOWS_MCP
      if [[ $profile == *-wsl2 ]]; then
        if HM_WINDOWS_MCP=$(type -P 1password-mcp.exe) && [[ $HM_WINDOWS_MCP == /mnt/* ]]; then
          export HM_WINDOWS_MCP
        else
          echo "Windows 1password-mcp.exe unavailable on PATH. Skipping the MCP link." >&2
        fi
      fi
      printf 'Applying %s from %s\n' "$profile" "$HM_CHECKOUT"
      exec nix run .#home-manager -- switch -b pre-hm --impure --flake ".#$profile" "$@"
    ''
  );

  provision = app "provision" "Provision public Git and SSH identities from 1Password" (
    "profile=\n"
    + selectProfile
    + ''
      export PATH=${
        lib.makeBinPath [
          pkgs.git
          pkgs.openssh
        ]
      }:$PATH
      case $profile in
        *-wsl2) op=op.exe ;;
        *-linux) op=${launchers.desktopOp}/bin/op ;;
        *) op=${pkgs._1password-cli}/bin/op ;;
      esac
      exec ${pkgs.python3}/bin/python3 -I ${./provision.py} ${public} "$profile" "$op" "$@"
    ''
  );

  update = app "update" "Refresh upstream agent pins and optionally flake inputs" (
    builtins.readFile ./update.sh
  );

  upgrade = app "upgrade" "Refresh pins and activate the saved profile" (
    "profile=\n"
    + selectProfile
    + ''
      nix run .#update -- "$@"
      # Re-evaluate the switch app with the new locks.
      exec nix run .#switch -- --profile "$profile"
    ''
  );
}
