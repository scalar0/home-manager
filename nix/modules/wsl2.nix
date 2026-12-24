{
  config,
  lib,
  profile,
  ...
}:
let
  mcp = builtins.getEnv "HM_WINDOWS_MCP";
  # Keep large builds off a tmpfs /tmp.
  tmp = "${config.home.homeDirectory}/.local/state/wsl-rootfs/tmp";
in
{
  home.file.".local/bin/1password-mcp" = lib.mkIf (profile.windowsIntegration && mcp != "") {
    source = config.lib.file.mkOutOfStoreSymlink mcp;
  };
  home.file.".ssh/sshd_config".source = ../files/sshd_config;
  home.sessionVariables.TMPDIR = tmp;
  systemd.user.tmpfiles.rules = [ "d ${tmp} 0700 - - 7d" ];

  home.activation.buildTemporaryDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg tmp}
    run chmod 700 ${lib.escapeShellArg tmp}
  '';
}
