# Shared instructions and managed settings for Claude Code and Codex.
{
  config,
  pkgs,
  lib,
  profile,
  env,
  ...
}:
let
  agentInstructions = "${env.home}/${profile.repositoryPath}/nix/files/agents/AGENTS.md";
  codexTemplate = pkgs.runCommand "codex-config.toml" { } ''
    ${pkgs.remarshal}/bin/toml2json ${../files/codex/config.toml} >/dev/null
    cp ${../files/codex/config.toml} "$out"
  '';
  writePrivateSettings = pkgs.writeShellScript "write-private-agent-settings" ''
    set -euo pipefail
    destination=$1
    temporary=$(${pkgs.coreutils}/bin/mktemp -- "$destination.XXXXXX")
    trap '${pkgs.coreutils}/bin/rm -f -- "$temporary"' EXIT

    ${pkgs.coreutils}/bin/cat > "$temporary"
    case "$destination" in
      *.json) ${pkgs.jq}/bin/jq -se 'length == 1 and (.[0] | type) == "object"' "$temporary" >/dev/null ;;
      *.toml) ${pkgs.remarshal}/bin/toml2json "$temporary" >/dev/null ;;
    esac
    ${pkgs.coreutils}/bin/chmod 600 "$temporary"
    ${pkgs.coreutils}/bin/mv -fT -- "$temporary" "$destination"
  '';
in
{
  # Claude Code and Codex share one instruction file.
  # Writable links into the clone, so edits from either agent land in Git.
  home.file = {
    ".claude/CLAUDE.md".source = config.lib.file.mkOutOfStoreSymlink agentInstructions;
    ".codex/AGENTS.md".source = config.lib.file.mkOutOfStoreSymlink agentInstructions;
    ".local/share/bash-completion/completions/codex".source =
      pkgs.runCommand "codex-bash-completion" { }
        ''
          export CODEX_HOME="$TMPDIR/codex-home"
          mkdir -p "$CODEX_HOME"
          ${pkgs.codex}/bin/codex completion bash > "$out"
        '';
  };

  home.activation = {
    # Claude Code writes settings.json itself, for example on /model, so it stays a real file.
    # The keys in the managed file win. Claude Code keeps the keys that the managed file does not set.
    claudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      settings=${lib.escapeShellArg "${env.home}/.claude/settings.json"}
      run mkdir -p ${lib.escapeShellArg "${env.home}/.claude"}
      if [[ -f $settings ]]; then
        merged=$(${pkgs.jq}/bin/jq -se '
          if length == 2 and all(.[]; type == "object") then .[0] * .[1]
          else error("Expected two JSON settings objects.")
          end
        ' "$settings" ${../files/claude/settings.json})
      else
        merged=$(${pkgs.coreutils}/bin/cat ${../files/claude/settings.json})
      fi
      if [[ ! -v DRY_RUN ]]; then
        printf '%s\n' "$merged" | ${writePrivateSettings} "$settings"
      fi
    '';

    # windowsLinks resolves the Windows profile used for both links and deny rules.
    codexConfig = lib.hm.dag.entryAfter [ "linkGeneration" "windowsLinks" ] ''
      run mkdir -p ${lib.escapeShellArg "${env.home}/.codex"}
      if [[ ! -v DRY_RUN ]]; then
        (
          settings=${lib.escapeShellArg "${env.home}/.codex/config.toml"}
          managed=$(
            ${pkgs.coreutils}/bin/cat ${codexTemplate}
            printf '\n[permissions.workspace-no-cloud.filesystem]\n'
            ${pkgs.jq}/bin/jq -nr --arg windows "$windows" --args '
              $ARGS.positional[] as $dir |
              ("~/" + $dir), ($windows + "/" + $dir) |
              @json + " = \"deny\""
            ' ${lib.escapeShellArgs env.cloudConfigDirs}
          )
          settingsText=$managed
          if [[ -f $settings ]]; then
            current=$(${pkgs.remarshal}/bin/toml2json "$settings")
            managedJson=$(${pkgs.remarshal}/bin/toml2json <<<"$managed")
            merged=$(${pkgs.jq}/bin/jq -S --argjson managed "$managedJson" '
              del(.sandbox_mode, .sandbox_workspace_write) |
              . * $managed |
              .permissions[$managed.default_permissions] = $managed.permissions[$managed.default_permissions]
            ' <<<"$current")
            if [[ "$(${pkgs.jq}/bin/jq -S . <<<"$current")" != "$merged" ]]; then
              settingsText=$(${pkgs.remarshal}/bin/json2toml <<<"$merged")
            elif [[ $(${pkgs.coreutils}/bin/stat -c '%a' -- "$settings") == 600 && ! -L $settings ]]; then
              exit 0
            else
              settingsText=$(${pkgs.coreutils}/bin/cat "$settings")
            fi
          fi
          printf '%s\n' "$settingsText" | ${writePrivateSettings} "$settings"
        )
      fi
    '';

    # Git uses the Windows OpenSSH client from the managed gitconfig.
    # A clone failure does not stop activation. Unlock the SSH agent and switch again.
    codexRules = lib.hm.dag.entryAfter [ "windowsLinks" ] ''
      # BatchMode stops SSH prompts, and the time limit stops a wait on the SSH agent.
      if [[ ! -d ${env.home}/.codex/rules ]]; then
        run env PATH=/usr/bin:/bin \
          GIT_SSH_COMMAND="/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes -o ConnectTimeout=15" \
          ${pkgs.coreutils}/bin/timeout 120 \
          ${pkgs.git}/bin/git clone ${lib.escapeShellArg profile.codexRulesRepository} ${env.home}/.codex/rules \
          || warnEcho "Cannot clone the Codex rules. Check GitHub SSH access, then switch again."
      fi
    '';
  };
}
