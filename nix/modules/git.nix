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
    target=/mnt/c/Users/me/.config/git
    link=${lib.escapeShellArg "${env.home}/.config/git"}
    if [[ ! -d $target ]]; then
      warnEcho "Skipped the Git config link. The Windows directory $target does not exist."
    elif [[ ! -L $link || $(readlink -- "$link") != "$target" ]]; then
      if [[ -d $link && ! -L $link ]]; then
        run rmdir -- "$link"
      fi
      run mkdir -p -- "$(dirname -- "$link")"
      run ln -sT -- "$target" "$link"
    fi
  '';
}
