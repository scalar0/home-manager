{
  config,
  pkgs,
  lib,
  profile,
  ...
}:
let
  inherit (profile) windowsIntegration headless;
  # The Windows account must have the same name as the Linux account.
  windowsGit = "/mnt/c/Users/${config.home.username}/.config/git";
  identities = if windowsIntegration then windowsGit else "~/.config/git";
  darwin = pkgs.stdenv.hostPlatform.isDarwin;
  socket =
    if darwin then
      "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
    else
      "~/.1password/agent.sock";
  signer =
    if darwin then
      "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
    else
      "/opt/1Password/op-ssh-sign";
in
{
  programs.git = {
    enable = true;
    includes = [ { path = "${identities}/identities.gitconfig"; } ];
    settings = {
      merge.mergiraf = {
        name = "mergiraf";
        driver = "${lib.getExe pkgs.mergiraf} merge --git %O %A %B -s %S -x %X -y %Y -p %P -l %L";
      };
    }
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
    };
  };

  xdg.configFile = {
    "git/config".text = lib.mkBefore (builtins.readFile ../files/git/config);
    "git/.gitcommit".source = ../files/git/.gitcommit;
    # Restrict the driver to formats Mergiraf understands.
    "git/attributes".source = pkgs.runCommand "mergiraf-gitattributes" { } ''
      ${lib.getExe pkgs.mergiraf} languages --gitattributes > "$out"
    '';
  };
}
