# Claude Code, Codex, their shared instructions and managed settings, and rtk.
{
  config,
  pkgs,
  lib,
  profile,
  env,
  ...
}:
let
  rtkBin = "${env.localBin}/rtk";
  agentInstructions = "${env.home}/${profile.repositoryPath}/nix/files/agents/AGENTS.md";
  # The build converts the managed Codex config to JSON, so an invalid TOML file fails the build.
  codexManaged = pkgs.runCommand "codex-config.json" { } ''
    ${pkgs.remarshal}/bin/toml2json ${../files/codex/config.toml} > "$out"
  '';
in
{
  # Claude Code and Codex share one instruction file.
  # Writable links into the clone, so edits from either agent land in Git.
  home.file = {
    ".claude/CLAUDE.md".source = config.lib.file.mkOutOfStoreSymlink agentInstructions;
    ".codex/AGENTS.md".source = config.lib.file.mkOutOfStoreSymlink agentInstructions;
  };

  home.activation = {
    # The native installer puts the launcher into ~/.local/bin. Claude Code then updates itself.
    claudeCode = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ ! -x ${env.localBin}/claude ]]; then
        run env PATH=${env.installerPath} bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
      fi
    '';

    # Claude Code writes settings.json itself, for example on /model, so it stays a real file.
    # The keys in the managed file win. Claude Code keeps the keys that the managed file does not set.
    claudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      settings=${env.home}/.claude/settings.json
      run mkdir -p ${env.home}/.claude
      if [[ -f $settings ]]; then
        merged=$(${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$settings" ${../files/claude/settings.json})
      else
        merged=$(cat ${../files/claude/settings.json})
      fi
      if [[ ! -v DRY_RUN ]]; then
        printf '%s\n' "$merged" >"$settings.tmp" && mv -f "$settings.tmp" "$settings"
      fi
    '';

    # The official installer puts the latest release into ~/.local/bin after a SHA-256 check.
    # It has no update command, so an upgrade runs it only when the latest tag differs.
    # A switch runs it only when rtk is missing.
    # The installer script comes from the same tag as the release, not from the changing master branch.
    # A failed update keeps the installed version and does not stop activation.
    rtk = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ${env.upgrade} || [[ ! -x ${rtkBin} ]]; then
        installed=""
        if [[ -x ${rtkBin} ]]; then
          installed=v$(${rtkBin} --version | ${pkgs.gawk}/bin/awk '{print $2}')
        fi
        latest=$(${pkgs.curl}/bin/curl -fsSI https://github.com/rtk-ai/rtk/releases/latest \
          | ${pkgs.gnused}/bin/sed -nE 's|^location: .*/tag/([^[:space:]]+).*|\1|Ip') || latest=""
        if [[ -z $latest ]]; then
          if [[ -z $installed ]]; then
            errorEcho "Cannot find the latest rtk release."
            exit 1
          fi
          warnEcho "Cannot find the latest rtk release. Keeping $installed."
        elif [[ $latest != "$installed" ]]; then
          if ! run env RTK_VERSION="$latest" PATH=${env.installerPath} \
            sh -c 'curl -fsSL "https://raw.githubusercontent.com/rtk-ai/rtk/$RTK_VERSION/install.sh" | sh'; then
            if [[ -z $installed ]]; then
              errorEcho "Cannot install rtk $latest."
              exit 1
            fi
            warnEcho "Cannot update rtk to $latest. Keeping $installed. Switch again later."
          fi
        fi
      fi
    '';

    # The native installer puts the launcher into ~/.local/bin. Codex then updates itself.
    # CODEX_NON_INTERACTIVE stops the "Start Codex now?" prompt, which would block activation.
    # Each switch writes the bash completion again, because Codex updates itself between switches.
    codex = lib.hm.dag.entryAfter [ "writeBoundary" "linkGeneration" ] ''
      codex=${env.localBin}/codex
      if [[ ! -x $codex ]]; then
        run env CODEX_NON_INTERACTIVE=1 PATH=${env.installerPath} \
          sh -c 'curl -fsSL https://chatgpt.com/codex/install.sh | sh'
      fi
      completions=${env.home}/.local/share/bash-completion/completions
      if [[ -x $codex && ! -v DRY_RUN ]]; then
        mkdir -p "$completions"
        "$codex" completion bash >"$completions/codex.tmp" && mv -f "$completions/codex.tmp" "$completions/codex"
      fi
    '';

    # Codex writes config.toml itself (project trust, hook trust, tooltips), so it stays a real file.
    # The first switch copies the managed file with its comments.
    # Later switches merge it in: the managed keys win, and Codex keeps the other keys.
    # A switch rewrites the file only when the merge changes a value. The rewrite drops the comments.
    codexConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      config=${env.home}/.codex/config.toml
      run mkdir -p ${env.home}/.codex
      if [[ ! -f $config ]]; then
        run install -m 644 ${../files/codex/config.toml} "$config"
      else
        current=$(${pkgs.remarshal}/bin/toml2json "$config")
        merged=$(${pkgs.jq}/bin/jq -s '.[0] * .[1]' <(printf '%s' "$current") ${codexManaged})
        if [[ "$(${pkgs.jq}/bin/jq -S . <<<"$current")" != "$(${pkgs.jq}/bin/jq -S . <<<"$merged")" && ! -v DRY_RUN ]]; then
          printf '%s' "$merged" | ${pkgs.remarshal}/bin/json2toml >"$config.tmp" && mv -f "$config.tmp" "$config"
        fi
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
