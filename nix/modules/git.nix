{
  config,
  pkgs,
  lib,
  profile,
  vcs,
  ...
}:
let
  inherit (profile) windowsIntegration headless;
  windowsGit = "/mnt/c/Users/me/.config/git";
  identities = if windowsIntegration then windowsGit else "~/.config/git";
  darwin = pkgs.stdenv.hostPlatform.isDarwin;
  socket =
    if darwin then
      "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
    else
      "~/.1password/agent.sock";
  signer =
    if darwin then
      "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/1Password.app/Contents/MacOS/op-ssh-sign"
    else
      "${pkgs._1password-gui}/bin/op-ssh-sign";
in
{
  programs.git = {
    enable = true;
    includes =
      if vcs.enable then vcs.git.includes else [ { path = "${identities}/identities.gitconfig"; } ];
    settings =
      lib.optionalAttrs vcs.enable vcs.git.settings
      // lib.optionalAttrs (!headless) {
        commit.gpgsign = true;
        core.editor = "code --wait";
        diff.tool = "vscode";
        diff.guitool = "vscode";
        gpg.ssh.program = if windowsIntegration then "op-ssh-sign-wsl.exe" else signer;
        # Keep the inner quotes around the macOS socket path for OpenSSH.
        core.sshCommand =
          if windowsIntegration then
            "/mnt/c/Windows/System32/OpenSSH/ssh.exe"
          else
            lib.escapeShellArgs [
              "${pkgs.openssh}/bin/ssh"
              "-o"
              "IdentityAgent=\"${socket}\""
            ];
      }
      // lib.optionalAttrs windowsIntegration {
        merge.mergiraf = {
          name = "mergiraf";
          driver = "${lib.getExe pkgs.mergiraf} merge --git %O %A %B -s %S -x %X -y %Y -p %P -l %L";
        };
      };
  };

  xdg.configFile = {
    "git/config".text = lib.mkBefore (builtins.readFile ../files/git/config);
    "git/.gitcommit".source = ../files/git/.gitcommit;
    # Restrict the driver to formats Mergiraf understands.
    "git/attributes" = lib.mkIf windowsIntegration {
      source = pkgs.runCommand "mergiraf-gitattributes" { } ''
        ${lib.getExe pkgs.mergiraf} languages --gitattributes > "$out"
      '';
    };
  };

  home.activation.gitDirectory = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    source ${../files/migrate-git.sh} ${lib.escapeShellArg (lib.optionalString profile.wsl2 windowsGit)}
  '';
}
