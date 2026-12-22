{
  config,
  pkgs,
  lib,
  account,
  wsl2,
  headless,
  windowsIntegration,
  gitSsh,
  env,
  ...
}:
let
  checkoutFile = path: "${account.checkout}/${path}";
  linkFromCheckout = path: config.lib.file.mkOutOfStoreSymlink (checkoutFile path);
  codexSettings = builtins.fromTOML (builtins.readFile ../files/codex/config.toml);
  installers = import ../installers.nix { inherit pkgs env; };
  claude = lib.escapeShellArg env.claude;
  codex = lib.escapeShellArg env.codex;
  rules = lib.escapeShellArg "${env.codexHome}/rules";
  installAfter = if wsl2 then "buildTemporaryDirectory" else "writeBoundary";
  # The switch app sets HM_UPGRADE for tool upgrades.
  upgrade = "[[ \${HM_UPGRADE-} == 1 ]]";
in
{
  home.file = {
    ".claude/CLAUDE.md".source = linkFromCheckout "nix/files/agents/AGENTS.md";
    # The 1Password plugin launches the desktop MCP server. Keep the shared file intact.
    ".codex/config.toml" = lib.mkIf headless {
      source = (pkgs.formats.toml { }).generate "codex-headless.toml" (
        codexSettings
        // {
          plugins = codexSettings.plugins // {
            "1password@1password".enabled = false;
          };
        }
      );
    };
    ".codex/AGENTS.md".source = linkFromCheckout "nix/files/agents/AGENTS.md";
    ".local/share/bash-completion/completions/codex".text = ''
      if [[ -x ${codex} ]]; then
        source <(${codex} completion bash)
      fi
    '';
  };

  home.activation = {
    claudeInstall = lib.hm.dag.entryBetween [ "linkGeneration" ] [ installAfter ] ''
      if [[ ! -x ${claude} ]]; then
        run ${installers.installClaude}
      elif ${upgrade}; then
        run ${installers.updateClaude}
      fi
    '';

    # Install Codex before Home Manager removes the old package from the profile.
    codexInstall = lib.hm.dag.entryBetween [ "installPackages" "linkGeneration" ] [ installAfter ] ''
      if ${upgrade} || [[ ! -x ${codex} ]]; then
        run ${installers.installCodex}
      fi
    '';

    # Claude Code follows only the first symlink when it saves settings.
    agentSettingsLinks = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      source ${../files/ensure-link.sh}
      linkAgentSettings() {
        if [[ ! -f $1 ]]; then
          errorEcho "Agent settings file $1 does not exist."
          return 1
        fi
        ensureLink "$1" "$2"
      }

      linkAgentSettings ${
        lib.escapeShellArgs [
          (checkoutFile "nix/files/claude/settings.json")
          "${env.home}/.claude/settings.json"
        ]
      }
      ${lib.optionalString (!headless) ''
        linkAgentSettings ${
          lib.escapeShellArgs [
            (checkoutFile "nix/files/codex/config.toml")
            "${env.codexHome}/config.toml"
          ]
        }
      ''}
      unset -f linkAgentSettings ensureLink
    '';

    codexRules =
      lib.hm.dag.entryAfter [ (if windowsIntegration then "windowsGit" else "linkGeneration") ]
        ''
          # BatchMode stops SSH prompts, and the time limit stops a wait on the SSH agent.
          if [[ ! -d ${rules} ]]; then
            run env PATH=/usr/bin:/bin \
              GIT_SSH_COMMAND=${lib.escapeShellArg "${gitSsh} -o BatchMode=yes -o ConnectTimeout=15"} \
              ${pkgs.coreutils}/bin/timeout 120 \
              ${pkgs.git}/bin/git clone git@github.com:scalar0/rules.git ${rules} \
              || warnEcho "Cannot clone the Codex rules. Check GitHub SSH access, then switch again."
          fi
        '';
  };
}
