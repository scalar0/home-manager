{ pkgs }:
let
  inherit (pkgs) lib;
in
# Keep the original nix run commands as aliases for the deployment script.
lib.genAttrs [ "switch" "update" "upgrade" ] (name: {
  type = "app";
  meta.description = "Run deploy.sh ${name} in the Home Manager checkout";
  program = lib.getExe (
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.nix ];
      text = ''
        exec ${pkgs.bash}/bin/bash "$HOME/.config/home-manager/deploy.sh" ${name} "$@"
      '';
    }
  );
})
