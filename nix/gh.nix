{
  pkgs,
  vcs,
  op,
  gh ? "${pkgs.gh}/bin/gh",
}:
let
  inherit (pkgs) lib;
  select = id: ref: "${id}) ref=${lib.escapeShellArg ref} ;;";
  wrapper = pkgs.writeShellApplication {
    name = "gh";
    text = ''
      set +x
      unset GH_TOKEN GITHUB_TOKEN GH_DEBUG
      case "''${1-}" in
        --version|version|--help|help|completion|__complete*)
          exec ${gh} "$@" ;;
        auth)
          if [[ $# != 2 || $2 != status ]]; then
            echo "Use 1Password to manage GitHub credentials." >&2
            exit 2
          fi ;;
      esac
      case "''${GH_IDENTITY-${vcs.defaultIdentity}}" in
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList select vcs.tokens)}
        *) echo "Unknown GH_IDENTITY. Check nix/identities.nix." >&2; exit 2 ;;
      esac
      # Read exactly one field. Windows op.exe cannot launch Linux gh via op run.
      if ! GH_TOKEN=$(${op} read --no-newline "$ref" 2>/dev/null) || [[ ! $GH_TOKEN =~ ^[[:alnum:]_]+$ ]]; then
        echo "Cannot read the GitHub token from 1Password." >&2
        exit 1
      fi
      unset OP_SERVICE_ACCOUNT_TOKEN OP_CONNECT_TOKEN "''${!OP_SESSION_@}"
      export GH_TOKEN
      exec ${gh} "$@"
    '';
  };
in
pkgs.runCommand "gh-1password" { meta.mainProgram = "gh"; } ''
  mkdir -p "$out/bin"
  ln -s ${wrapper}/bin/gh "$out/bin/gh"
  ln -s ${pkgs.gh}/share "$out/share"
''
