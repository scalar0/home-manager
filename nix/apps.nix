{ pkgs, profiles }:
let
  inherit (pkgs) lib;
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
          # The agent settings link to this checkout.
          if [[ ! . -ef $HOME/.config/home-manager ]]; then
            echo "Run nix run .#${name} from $HOME/.config/home-manager." >&2
            exit 2
          fi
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
          *) break ;;
        esac
      done
    ''
    + selectProfile
    + ''
      printf 'Applying %s\n' "$profile"
      exec nix run .#home-manager -- switch -b pre-hm --impure --flake ".#$profile" "$@"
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
