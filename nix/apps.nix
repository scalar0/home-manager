{ pkgs, profiles }:
let
  inherit (pkgs) lib;
  app = name: description: text: {
    type = "app";
    meta = { inherit description; };
    program = lib.getExe (
      pkgs.writeShellApplication {
        inherit name;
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

  noArguments = ''
    if (( $# )); then
      echo "This command takes no arguments." >&2
      exit 2
    fi
  '';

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
    # A previous WSL2 generation may have linked this directory into Windows.
    if [[ $profile != *-wsl2 && -L $HOME/.config/git && $(readlink "$HOME/.config/git") == /mnt/* ]]; then
      echo "Git settings point into Windows. Move the link before using local Git settings." >&2
      exit 2
    fi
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
            echo "Agent versions follow flake.lock. Use nix run .#upgrade to update all inputs and switch." >&2
            exit 2
            ;;
          *) break ;;
        esac
      done
    ''
    + selectProfile
    + ''
      printf 'Applying %s from %s\n' "$profile" "$HM_CHECKOUT"
      exec nix run .#home-manager -- switch -b pre-hm --impure --flake ".#$profile" "$@"
    ''
  );

  update = app "update" "Update the locked flake inputs" (
    noArguments
    + ''
      exec nix flake update
    ''
  );

  upgrade = app "upgrade" "Update the locked flake inputs and activate the saved profile" (
    noArguments
    + "profile=\n"
    + selectProfile
    + ''
      nix flake update
      # Re-evaluate the switch app with the new lock.
      exec nix run .#switch -- --profile "$profile"
    ''
  );
}
