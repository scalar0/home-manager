# The WSL Git overrides and the merge driver attributes.
{ pkgs, ... }:
{
  home.file = {
    # WSL overrides on top of the shared Windows ~/.config/git/config. Home Manager's
    # programs.git would write ~/.config/git/config, which is inside the Windows directory.
    ".gitconfig".source = ../files/git/wsl.gitconfig;
    ".gitattributes".source = pkgs.runCommand "mergiraf-gitattributes" { } ''
      ${pkgs.mergiraf}/bin/mergiraf languages --gitattributes > "$out"
    '';
  };
}
