{
  config,
  pkgs,
  lib,
  account,
  env,
  ...
}:
let
  checkoutFile = path: "${account.checkout}/${path}";
  linkFromCheckout = path: config.lib.file.mkOutOfStoreSymlink (checkoutFile path);
  claude = lib.escapeShellArg "${env.localBin}/claude";
  codexHome = "${env.home}/.codex";
  codex = lib.escapeShellArg "${env.localBin}/codex";
  installerPath = lib.escapeShellArg "${lib.makeBinPath [ pkgs.curl ]}:${env.localBin}:/usr/bin:/bin";
  installerTmp = lib.escapeShellArg env.tmp;
  downloadInstaller = url: ''
    set -euo pipefail
    export PATH=${installerPath}
    export TMPDIR=${installerTmp}

    installer=$(mktemp)
    trap 'rm -f -- "$installer"' EXIT
    curl --proto '=https' --tlsv1.2 -fsSL --output "$installer" ${lib.escapeShellArg url}
  '';
  installClaude = pkgs.writeShellScript "install-claude" ''
    ${downloadInstaller "https://claude.ai/install.sh"}
    /bin/bash "$installer"
  '';
  installCodex = pkgs.writeShellScript "install-codex" ''
    export CODEX_HOME=${lib.escapeShellArg codexHome}
    export CODEX_INSTALL_DIR=${lib.escapeShellArg env.localBin}
    export CODEX_NON_INTERACTIVE=1
    ${downloadInstaller "https://chatgpt.com/codex/install.sh"}
    /bin/sh "$installer" --release latest
  '';
in
{
  home.file = {
    ".claude/CLAUDE.md".source = linkFromCheckout "nix/files/agents/AGENTS.md";
    ".codex/AGENTS.md".source = linkFromCheckout "nix/files/agents/AGENTS.md";
    ".local/share/bash-completion/completions/codex".text = ''
      if [[ -x ${codex} ]]; then
        source <(${codex} completion bash)
      fi
    '';
  };

  home.activation = {
    claudeInstall = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "buildTemporaryDirectory" ] ''
      if [[ ! -x ${claude} ]]; then
        run ${installClaude}
      elif ${env.upgrade}; then
        run env PATH=${installerPath} TMPDIR=${installerTmp} ${claude} update
      fi
    '';

    # Install Codex before Home Manager removes the old package from the profile.
    codexInstall =
      lib.hm.dag.entryBetween [ "installPackages" "linkGeneration" ] [ "buildTemporaryDirectory" ]
        ''
          if ${env.upgrade} || [[ ! -x ${codex} ]]; then
            run ${installCodex}
          fi
        '';

    # Claude Code follows only the first symlink when it saves settings.
    agentSettingsLinks = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      linkAgentSettings() {
        local source=$1 destination=$2
        if [[ ! -f $source ]]; then
          errorEcho "Agent settings file $source does not exist."
          return 1
        fi
        if [[ -L $destination && $(readlink -- "$destination") == "$source" ]]; then
          return
        fi
        if [[ -L $destination || -f $destination ]]; then
          run mv --update=none-fail -T -- "$destination" "$destination.''${HOME_MANAGER_BACKUP_EXT:-pre-hm}"
        fi
        run mkdir -p -- "$(dirname -- "$destination")"
        run ln -sT -- "$source" "$destination"
      }

      linkAgentSettings ${
        lib.escapeShellArgs [
          (checkoutFile "nix/files/claude/settings.json")
          "${env.home}/.claude/settings.json"
        ]
      }
      linkAgentSettings ${
        lib.escapeShellArgs [
          (checkoutFile "nix/files/codex/config.toml")
          "${codexHome}/config.toml"
        ]
      }
      unset -f linkAgentSettings
    '';

    # Git uses the Windows OpenSSH client from the managed gitconfig.
    # A clone failure does not stop activation. Unlock the SSH agent and switch again.
    codexRules = lib.hm.dag.entryAfter [ "windowsGit" ] ''
      # BatchMode stops SSH prompts, and the time limit stops a wait on the SSH agent.
      if [[ ! -d ${env.home}/.codex/rules ]]; then
        run env PATH=/usr/bin:/bin \
          GIT_SSH_COMMAND="/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes -o ConnectTimeout=15" \
          ${pkgs.coreutils}/bin/timeout 120 \
          ${pkgs.git}/bin/git clone git@github.com:scalar0/rules.git ${env.home}/.codex/rules \
          || warnEcho "Cannot clone the Codex rules. Check GitHub SSH access, then switch again."
      fi
    '';
  };
}
