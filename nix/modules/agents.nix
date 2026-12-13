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
  installers = import ../installers.nix { inherit pkgs env; };
  claude = lib.escapeShellArg env.claude;
  codex = lib.escapeShellArg env.codex;
  # The switch app sets HM_UPGRADE=1 when it gets --upgrade.
  upgrade = "[[ \${HM_UPGRADE-} == 1 ]]";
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
        run ${installers.installClaude}
      elif ${upgrade}; then
        run ${installers.updateClaude}
      fi
    '';

    # Install Codex before Home Manager removes the old package from the profile.
    codexInstall =
      lib.hm.dag.entryBetween [ "installPackages" "linkGeneration" ] [ "buildTemporaryDirectory" ]
        ''
          if ${upgrade} || [[ ! -x ${codex} ]]; then
            run ${installers.installCodex}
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
          "${env.codexHome}/config.toml"
        ]
      }
      unset -f linkAgentSettings
    '';

    # Git uses the Windows OpenSSH client from the managed gitconfig.
    # A clone failure does not stop activation. Unlock the SSH agent and switch again.
    codexRules = lib.hm.dag.entryAfter [ "windowsGit" ] ''
      # BatchMode stops SSH prompts, and the time limit stops a wait on the SSH agent.
      if [[ ! -d ${env.codexHome}/rules ]]; then
        run env PATH=/usr/bin:/bin \
          GIT_SSH_COMMAND="/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes -o ConnectTimeout=15" \
          ${pkgs.coreutils}/bin/timeout 120 \
          ${pkgs.git}/bin/git clone git@github.com:scalar0/rules.git ${env.codexHome}/rules \
          || warnEcho "Cannot clone the Codex rules. Check GitHub SSH access, then switch again."
      fi
    '';
  };
}
