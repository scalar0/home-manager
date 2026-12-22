{
  env,
  lib,
  pkgs,
  headless,
  windowsIntegration,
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
    if headless then
      "${pkgs.openssh}/bin/ssh"
    else if windowsIntegration then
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
    if windowsIntegration then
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
        ".config/git/config" =
          if headless then
            {
              # Keep the shared identity include and let the user's SSH agent handle keys.
              source = pkgs.runCommand "headless-gitconfig" { nativeBuildInputs = [ pkgs.git ]; } ''
                cat ${../files/git/config} > config
                git config --file config --unset commit.gpgsign
                git config --file config --unset core.editor
                git config --file config --remove-section diff
                mv config "$out"
              '';
            }
          else
            {
              text =
                lib.generators.toGitINI {
                  core.sshCommand = gitSsh;
                  gpg.ssh.program = onePassword.signer;
                }
                + "\n"
                + builtins.readFile ../files/git/config;
            };
        ".config/git/.gitcommit".source = ../files/git/.gitcommit;
      };

  home.activation.windowsGit = lib.mkIf windowsIntegration (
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
