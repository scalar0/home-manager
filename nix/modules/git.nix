# The WSL Git overrides, the merge driver attributes, and the shared Git hooks.
{ pkgs, ... }:
{
  home.file = {
    # WSL overrides on top of the shared Windows ~/.config/git/config. Home Manager's
    # programs.git would write ~/.config/git/config, which is inside the Windows directory.
    ".gitconfig".source = ../files/git/wsl.gitconfig;
    ".gitattributes".source = pkgs.runCommand "mergiraf-gitattributes" { } ''
      ${pkgs.mergiraf}/bin/mergiraf languages --gitattributes > "$out"
    '';
    # Not under ~/.config/git, because that directory links to Windows.
    ".config/git-hooks" = {
      source = ../files/git-hooks;
      recursive = true;
    };
  };
}
