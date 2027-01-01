{ config, ... }:
let
  # Keep large builds off a tmpfs /tmp.
  tmp = "${config.home.homeDirectory}/.local/state/wsl-rootfs/tmp";
in
{
  home.sessionVariables.TMPDIR = tmp;
  # This rule creates the directory and cleans it.
  systemd.user.tmpfiles.rules = [ "d ${tmp} 0700 - - 7d" ];
}
