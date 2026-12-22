{
  env,
  lib,
  pkgs,
  wsl2,
  ...
}:
let
  # Scope 1Password to Git. OpenSSH needs the inner quotes around the macOS path.
  onePassword =
    if pkgs.stdenv.hostPlatform.isDarwin then
      {
        socket = "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock";
        signer = "/Applications/1Password.app/Contents/MacOS/op-ssh-sign";
      }
    else
      {
        socket = "~/.1password/agent.sock";
        signer = "/opt/1Password/op-ssh-sign";
      };
  gitSsh =
    if wsl2 then
      "/mnt/c/Windows/System32/OpenSSH/ssh.exe"
    else
      lib.escapeShellArgs [
        "${pkgs.openssh}/bin/ssh"
        "-o"
        "IdentityAgent=\"${onePassword.socket}\""
      ];
in
{
  _module.args.gitSsh = gitSsh;

  home.file =
    if wsl2 then
      {
        # WSL overrides on top of the shared Windows ~/.config/git/config. Home Manager's
        # programs.git would write ~/.config/git/config, which is inside the Windows directory.
        ".gitconfig".source = ../files/git/wsl.gitconfig;
        ".gitattributes".source = pkgs.runCommand "mergiraf-gitattributes" { } ''
          ${pkgs.mergiraf}/bin/mergiraf languages --gitattributes > "$out"
        '';
      }
    else
      {
        ".config/git/config".text =
          lib.generators.toGitINI {
            core.sshCommand = gitSsh;
            gpg.ssh.program = onePassword.signer;
          }
          + "\n"
          + builtins.readFile ../files/git/config;
        ".config/git/.gitcommit".source = ../files/git/.gitcommit;
      };

  home.activation.windowsGit = lib.mkIf wsl2 (
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      source ${../files/ensure-link.sh}
      target=/mnt/c/Users/me/.config/git
      if [[ -d $target ]]; then
        ensureLink "$target" ${lib.escapeShellArg "${env.home}/.config/git"}
      else
        warnEcho "Skipped the Git config link. The Windows directory $target does not exist."
      fi
      unset -f ensureLink
    ''
  );
}
