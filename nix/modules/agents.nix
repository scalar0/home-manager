{
  config,
  pkgs,
  lib,
  account,
  cloud,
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
  rules = lib.escapeShellArg "${env.codexHome}/rules";
in
{
  # Fetch private rules explicitly, only after interactive GitHub sign-in.
  home.packages = lib.optional cloud (
    pkgs.writeShellApplication {
      name = "dev-private";
      runtimeInputs = [
        pkgs.gh
        pkgs.git
      ];
      text = ''
        gh auth status --hostname github.com
        if [[ ! -e ${rules} ]]; then
          git -c credential.helper= -c 'credential.helper=!gh auth git-credential' \
            clone https://github.com/scalar0/rules.git ${rules}
        fi
      '';
    }
  );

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
  };

  home.activation = {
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

    codexRules = lib.mkIf (!cloud) (
      lib.hm.dag.entryAfter [ (if windowsIntegration then "windowsGit" else "linkGeneration") ] ''
        # BatchMode stops SSH prompts, and the time limit stops a wait on the SSH agent.
        if [[ ! -d ${rules} ]]; then
          run env PATH=/usr/bin:/bin \
            GIT_SSH_COMMAND=${lib.escapeShellArg "${gitSsh} -o BatchMode=yes -o ConnectTimeout=15"} \
            ${pkgs.coreutils}/bin/timeout 120 \
            ${pkgs.git}/bin/git clone git@github.com:scalar0/rules.git ${rules} \
            || warnEcho "Cannot clone the Codex rules. Check GitHub SSH access, then switch again."
        fi
      ''
    );
  };
}
