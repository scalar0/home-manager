{ env, lib, ... }:
{
  home.file.".ssh/sshd_config".source = ../files/sshd_config;
  home.sessionVariables.TMPDIR = env.tmp;
  systemd.user.tmpfiles.rules = [ "d ${env.tmp} 0700 - - 7d" ];

  home.activation.buildTemporaryDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg env.tmp}
    run chmod 700 ${lib.escapeShellArg env.tmp}
  '';
}
