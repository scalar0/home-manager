{
  config,
  pkgs,
  lib,
  profile,
  ...
}:
let
  inherit (config.home) homeDirectory;
  inherit (profile) hasDesktop;
  checkout = builtins.getEnv "HM_CHECKOUT";
  root = if checkout == "" then "${homeDirectory}/.config/home-manager" else checkout;
  instructions = config.lib.file.mkOutOfStoreSymlink "${root}/nix/files/agents/AGENTS.md";
  codexSettings = builtins.fromTOML (builtins.readFile ../files/codex/config.toml);
  headlessConfig = (pkgs.formats.toml { }).generate "codex-headless.toml" (
    lib.recursiveUpdate codexSettings {
      plugins."1password@1password".enabled = false;
      cli_auth_credentials_store = "file";
      mcp_oauth_credentials_store = "file";
    }
  );
  rules = lib.escapeShellArg "${homeDirectory}/.codex/rules";
  gitSsh = config.programs.git.settings.core.sshCommand or "${pkgs.openssh}/bin/ssh";
in
{
  home.file = {
    ".claude/CLAUDE.md".source = instructions;
    ".codex/AGENTS.md".source = instructions;
  };

  # One link owner across profiles avoids a collision with the writable desktop link.
  home.extraBuilderCommands = lib.mkIf (!hasDesktop) ''
    ln -s ${headlessConfig} "$out/codex-headless.toml"
  '';

  home.activation = {
    privateCredentialDirectories = lib.mkIf (!hasDesktop) (
      lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
        for dir in "$HOME/.codex" "$HOME/.claude" "$HOME/.config/gh"; do
          if [[ -L $dir ]]; then
            errorEcho "Refusing to set private credential permissions through a link at $dir."
            exit 1
          fi
          run ${pkgs.coreutils}/bin/install -d -m 0700 "$dir"
        done
      ''
    );

    checkCredentialFiles = lib.mkIf hasDesktop (
      lib.hm.dag.entryBefore [ "writeBoundary" ] ''
        for file in .codex/auth.json .codex/.credentials.json .claude/.credentials.json .git-credentials; do
          if [[ -s "$HOME/$file" ]]; then
            warnEcho "Review ~/$file for old credentials. See SECURITY.md before signing in."
          fi
        done
      ''
    );

    # Claude Code follows only the first symlink when it saves settings.
    agentSettingsLinks = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      source ${../files/ensure-link.sh}
      ensureLink ${lib.escapeShellArg "${root}/nix/files/claude/settings.json"} "$HOME/.claude/settings.json"
      ensureLink ${
        if !hasDesktop then
          ''"$newGenPath/codex-headless.toml"''
        else
          lib.escapeShellArg "${root}/nix/files/codex/config.toml"
      } "$HOME/.codex/config.toml"
      unset -f ensureLink
    '';

    codexRules = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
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
