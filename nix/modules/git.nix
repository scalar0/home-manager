{
  env,
  lib,
  pkgs,
  ...
}:
{
  home.file = {
    # WSL overrides on top of the shared Windows ~/.config/git/config. Home Manager's
    # programs.git would write ~/.config/git/config, which is inside the Windows directory.
    ".gitconfig".source = ../files/git/wsl.gitconfig;
    ".gitattributes".source = pkgs.runCommand "mergiraf-gitattributes" { } ''
      ${pkgs.mergiraf}/bin/mergiraf languages --gitattributes > "$out"
    '';
  };

  home.activation.windowsGit = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    source ${../files/ensure-link.sh}
    target=/mnt/c/Users/me/.config/git
    if [[ -d $target ]]; then
      ensureLink "$target" ${lib.escapeShellArg "${env.home}/.config/git"}
    else
      warnEcho "Skipped the Git config link. The Windows directory $target does not exist."
    fi
    unset -f ensureLink
  '';
}
