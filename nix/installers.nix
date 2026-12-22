{ pkgs, env }:
let
  inherit (pkgs) lib;
  installerPath = lib.escapeShellArg "${lib.makeBinPath [ pkgs.curl ]}:${env.localBin}:/usr/bin:/bin";
  installerTmp = if env.tmp == null then ''"''${TMPDIR:-/tmp}"'' else lib.escapeShellArg env.tmp;
  downloadInstaller = url: ''
    set -euo pipefail
    export PATH=${installerPath}
    export TMPDIR=${installerTmp}

    installer=$(mktemp)
    trap 'rm -f -- "$installer"' EXIT
    curl --proto '=https' --tlsv1.2 -fsSL --output "$installer" ${lib.escapeShellArg url}
  '';
in
{
  updateClaude = "env PATH=${installerPath} TMPDIR=${installerTmp} ${lib.escapeShellArg env.claude} update";
  installClaude = pkgs.writeShellScript "install-claude" ''
    ${downloadInstaller "https://claude.ai/install.sh"}
    /bin/bash "$installer"
  '';
  installCodex = pkgs.writeShellScript "install-codex" ''
    export CODEX_HOME=${lib.escapeShellArg env.codexHome}
    export CODEX_INSTALL_DIR=${lib.escapeShellArg env.localBin}
    export CODEX_NON_INTERACTIVE=1
    ${downloadInstaller "https://chatgpt.com/codex/install.sh"}
    /bin/sh "$installer" --release latest
  '';
}
