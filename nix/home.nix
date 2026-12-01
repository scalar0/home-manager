{ config, pkgs, lib, account, profile, packages, ... }:
let
  home = config.home.homeDirectory;
  state = "${home}/.local/state/wsl-rootfs";
  tmp = "${state}/tmp";
  cargoBin = "${home}/.cargo/bin";
  goBin = "${home}/go/bin";
  pnpmHome = "${home}/.local/share/pnpm";
  cargoTools = lib.importJSON ./cargo-tools.json;
  uv = "${home}/.local/bin/uv";
  rtkBin = "${home}/.local/bin/rtk";

  # Rustup installs this default toolchain. Projects select their own with rust-toolchain.toml.
  toolchain = (builtins.fromTOML (builtins.readFile ./rust-toolchain.toml)).toolchain;

  # Nix supplies the compiler, pkg-config, and C libraries for crate builds.
  # The binaries link to these store paths, so a change here rebuilds every tool.
  # The disk-backed TMPDIR keeps large builds out of a tmpfs /tmp.
  # Cargo runs from the home directory, so a project rust-toolchain.toml in the directory
  # where the switch starts cannot select the toolchain for these builds.
  cargoPath = lib.makeBinPath (with pkgs; [ rustup stdenv.cc gnumake pkg-config perl coreutils bash ]);
  cargoPkgConfigPath = "${pkgs.openssl.dev}/lib/pkgconfig";
  cargoFingerprint = builtins.hashString "sha256" "${cargoPath}:${cargoPkgConfigPath}";
  cargo = "${pkgs.coreutils}/bin/env -C ${home} PATH=${cargoPath}:/usr/bin:/bin PKG_CONFIG_PATH=${cargoPkgConfigPath} TMPDIR=${tmp} ${pkgs.rustup}/bin/cargo";

  # Official install scripts need curl and the Ubuntu base tools: uname, tar, sha256sum, and others.
  # ~/.local/bin is on this PATH, so the installers do not try to add it to the shell files.
  installerPath = "${lib.makeBinPath (with pkgs; [ curl jq zstd ])}:${home}/.local/bin:/usr/bin:/bin";

  agentInstructions = "${home}/${profile.repositoryPath}/nix/files/agents/AGENTS.md";
  # The build converts the managed Codex config to JSON, so an invalid TOML file fails the build.
  codexManaged = pkgs.runCommand "codex-config.json" { } ''
    ${pkgs.remarshal}/bin/toml2json ${./files/codex/config.toml} > "$out"
  '';

  # Windows owns these settings. Each key is relative to the Linux home.
  # Each value is relative to the Windows user profile.
  windowsLinks = {
    ".aws" = ".aws";
    ".azure" = ".azure";
    ".config/git" = ".config/git";
  };
  linkToWindows = local: remote: ''
    target="$windows/${remote}"
    link=${lib.escapeShellArg "${home}/${local}"}
    if [[ ! -e $target ]]; then
      warnEcho "Skipped ${local}. The Windows path $target does not exist."
    elif [[ ! -L $link || $(readlink "$link") != "$target" ]]; then
      # An empty directory, for example one left by an older generation, gives way to the link.
      if [[ -d $link && ! -L $link ]]; then
        run rmdir "$link" 2>/dev/null || true
      fi
      if [[ -e $link || -L $link ]]; then
        errorEcho "$link already exists. Move it, then switch again."
        exit 1
      fi
      run mkdir -p "$(dirname "$link")"
      run ln -s "$target" "$link"
    fi
  '';
in
{
  home.username = account.username;
  home.homeDirectory = account.homeDirectory;
  home.stateVersion = "26.05";
  home.packages = packages;
  programs.home-manager.enable = true;
  nix.package = pkgs.nix;
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  xdg.mime.enable = false;
  programs.bash = {
    enable = true;
    enableCompletion = true;
    historyControl = [ "ignoreboth" ];
    historySize = 1000;
    historyFileSize = 2000;
    shellOptions = [ "histappend" "checkwinsize" "globstar" ];
    shellAliases = {
      ls = "ls --color=auto";
      grep = "grep --color=auto";
      ll = "ls -alF";
      la = "ls -A";
      l = "ls -CF";
      sg = "ast-grep";
    };
    # The prompt and the terminal title come from the original Ubuntu shell files.
    initExtra = ''
      export PATH="$HOME/.nix-profile/bin:${cargoBin}:${goBin}:$HOME/.local/bin:${pnpmHome}/bin:$PATH"
      PS1='\[\033[48;5;255m\]\u@\h:\T:\w\[\033[00m\]\$ '
      case "$TERM" in
        xterm* | rxvt*) PS1="\[\e]0;\u@\h: \w\a\]$PS1" ;;
      esac
    '';
  };
  # Colors for ls and less input filters, as in the original Ubuntu shell files.
  programs.dircolors.enable = true;
  programs.lesspipe.enable = true;
  # Direnv loads the devShell of a project flake from its .envrc (`use flake`).
  # Nix-direnv caches the shell and keeps it safe from garbage collection.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
  home.sessionPath = [
    "${home}/.nix-profile/bin"
    cargoBin
    goBin
    "${home}/.local/bin"
    "${pnpmHome}/bin"
  ];
  home.sessionVariables = {
    PNPM_HOME = pnpmHome;
    RIPGREP_CONFIG_PATH = "${home}/.ripgreprc";
    TMPDIR = tmp;
    UV_PYTHON_PREFERENCE = "only-managed";
  };
  home.file = {
    # WSL overrides on top of the shared Windows ~/.config/git/config. Home Manager's
    # programs.git would write ~/.config/git/config, which is inside the Windows directory.
    ".gitconfig".source = ./files/git/wsl.gitconfig;
    ".ripgreprc".source = ./files/ripgreprc;
    ".tmux.conf".source = ./files/tmux.conf;
    # Nextest reads [profile.*] only from a project's .config/nextest.toml, not from this path.
    ".config/nextest/config.toml".source = ./files/nextest/config.toml;
    # bash-completion loads user completions from this directory.
    # The xan package does not ship its completion, so the build generates it.
    ".local/share/bash-completion/completions/xan".source = pkgs.runCommand "xan-bash-completion" { } ''
      ${pkgs.xan}/bin/xan completions bash > "$out"
    '';
    ".gitattributes".source = pkgs.runCommand "mergiraf-gitattributes" { } ''
      ${pkgs.mergiraf}/bin/mergiraf languages --gitattributes > "$out"
    '';
    # Not under ~/.config/git, because that directory links to Windows.
    ".config/git-hooks" = { source = ./files/git-hooks; recursive = true; };
    # Claude Code and Codex share one instruction file.
    # Writable links into the clone, so edits from either agent land in Git.
    ".claude/CLAUDE.md".source = config.lib.file.mkOutOfStoreSymlink agentInstructions;
    ".codex/AGENTS.md".source = config.lib.file.mkOutOfStoreSymlink agentInstructions;
  };

  # Activation starts with an empty PATH, so each command uses an absolute path.
  home.activation = {
    buildTemporaryDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${tmp}
      run chmod 700 ${tmp}
    '';

    windowsLinks = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      windows=$(/usr/bin/wslpath -u "$(/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe \
        -NoProfile -NonInteractive -Command "[Environment]::GetFolderPath('UserProfile')" | tr -d '\r')")
      ${lib.concatStrings (lib.mapAttrsToList linkToWindows windowsLinks)}
    '';

    # Rustup installs the default toolchain and its components, and makes it the default.
    # Then it updates every installed toolchain, for example a project nightly.
    # Nixpkgs builds rustup without self-update. `just update` moves rustup itself.
    rustToolchain = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${pkgs.rustup}/bin/rustup toolchain install ${toolchain.channel} --no-self-update \
        --profile ${toolchain.profile} --component ${lib.concatStringsSep "," toolchain.components}
      run ${pkgs.rustup}/bin/rustup default ${toolchain.channel}
      run ${pkgs.rustup}/bin/rustup update --no-self-update
    '';

    # Cargo installs each missing or outdated tool.
    # Cargo's own freshness check rebuilt sccache at the same version, so this step compares
    # the installed versions with the latest crates.io versions itself.
    # If crates.io does not answer, an installed tool stays as it is.
    # A change of the Nix build tools rebuilds every tool with --force.
    cargoTools = lib.hm.dag.entryAfter [ "buildTemporaryDirectory" "rustToolchain" ] ''
      if [[ $(cat ${state}/cargo-build-env 2>/dev/null) != ${cargoFingerprint} ]]; then
        install=(--force ${lib.escapeShellArgs cargoTools.crates})
      else
        installed=$(${cargo} install --list | ${pkgs.gnused}/bin/sed -nE 's/^([^ ]+) v([^:]+):$/\1 \2/p')
        install=()
        for crate in ${lib.escapeShellArgs cargoTools.crates}; do
          latest=$(${pkgs.curl}/bin/curl -fsS -A 'home-manager activation' "https://crates.io/api/v1/crates/$crate" \
            | ${pkgs.jq}/bin/jq -r '.crate.max_stable_version') || latest=""
          if ! ${pkgs.gnugrep}/bin/grep -qx "$crate ''${latest:-.*}" <<<"$installed"; then
            install+=("$crate")
          fi
        done
      fi
      if (( ''${#install[@]} )); then
        run ${cargo} install --locked "''${install[@]}"
      fi
      [[ -v DRY_RUN ]] || echo ${cargoFingerprint} >${state}/cargo-build-env
    '';

    # The official installer installs uv into ~/.local/bin. Later switches update uv and its tools.
    # Home Manager owns the shell files, so the installer must not change PATH.
    uv = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ -x ${uv} ]]; then
        run ${uv} self update
        # --exclude-newer keeps releases newer than the profile age out of the tool upgrades.
        run ${uv} tool upgrade --all --exclude-newer "${toString profile.minimumReleaseAgeDays} days"
      else
        run env UV_NO_MODIFY_PATH=1 PATH=${installerPath} \
          sh -c 'curl -LsSf https://astral.sh/uv/install.sh | sh'
      fi
    '';

    # The native installer puts the launcher into ~/.local/bin. Claude Code then updates itself.
    claudeCode = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ ! -x ${home}/.local/bin/claude ]]; then
        run env PATH=${installerPath} bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
      fi
    '';

    # Claude Code writes settings.json itself, for example on /model, so it stays a real file.
    # The keys in the managed file win. Claude Code keeps the keys that the managed file does not set.
    claudeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      settings=${home}/.claude/settings.json
      run mkdir -p ${home}/.claude
      if [[ -f $settings ]]; then
        merged=$(${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$settings" ${./files/claude/settings.json})
      else
        merged=$(cat ${./files/claude/settings.json})
      fi
      if [[ ! -v DRY_RUN ]]; then
        printf '%s\n' "$merged" >"$settings.tmp" && mv -f "$settings.tmp" "$settings"
      fi
    '';

    # The official installer puts the latest release into ~/.local/bin after a SHA-256 check.
    # It has no update command, so this step runs it only when the latest tag differs.
    # The installer script comes from the same tag as the release, not from the changing master branch.
    # A failed update keeps the installed version and does not stop activation.
    rtk = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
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
        if ! run env RTK_VERSION="$latest" PATH=${installerPath} \
          sh -c 'curl -fsSL "https://raw.githubusercontent.com/rtk-ai/rtk/$RTK_VERSION/install.sh" | sh'; then
          if [[ -z $installed ]]; then
            errorEcho "Cannot install rtk $latest."
            exit 1
          fi
          warnEcho "Cannot update rtk to $latest. Keeping $installed. Switch again later."
        fi
      fi
    '';

    # Uv installs the newest stable CPython and makes it the default python.
    # A dry run does not install uv, so this step skips when uv is missing.
    python = lib.hm.dag.entryAfter [ "uv" ] ''
      if [[ -x ${uv} ]]; then
        latest=$(${uv} python list --only-downloads --output-format json \
          | ${pkgs.jq}/bin/jq -r -f ${./latest-python.jq})
        run ${uv} python install --default --preview-features python-install-default "$latest"
      else
        warnEcho "Skipped Python. uv is not installed yet."
      fi
    '';

    # Pnpm upgrades the global packages, then installs the newest stable Node.
    # minimumReleaseAge (minutes) keeps releases newer than the profile age out of global installs.
    # Pnpm writes ~/.config/pnpm/config.yaml itself, so this step sets the value instead of linking the file.
    # Pnpm's "latest" alias can select a prerelease, so the Node version comes from the release index.
    # Nixpkgs provides pnpm itself. `just update` moves it.
    node = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      latest=$(${pkgs.curl}/bin/curl -fsSL https://nodejs.org/dist/index.json \
        | ${pkgs.jq}/bin/jq -r -f ${./latest-node.jq})
      run env -C ${home} PNPM_HOME=${pnpmHome} PATH=${pnpmHome}/bin:/usr/bin:/bin \
        ${pkgs.pnpm}/bin/pnpm config set minimumReleaseAge ${toString (profile.minimumReleaseAgeDays * 1440)} --global
      run env -C ${home} PNPM_HOME=${pnpmHome} PATH=${pnpmHome}/bin:/usr/bin:/bin \
        ${pkgs.pnpm}/bin/pnpm update --global --latest
      run env -C ${home} PNPM_HOME=${pnpmHome} PATH=${pnpmHome}/bin:/usr/bin:/bin \
        ${pkgs.pnpm}/bin/pnpm runtime set node "$latest" --global
    '';

    # The native installer puts the launcher into ~/.local/bin. Codex then updates itself.
    # CODEX_NON_INTERACTIVE stops the "Start Codex now?" prompt, which would block activation.
    # Each switch writes the bash completion again, because Codex updates itself between switches.
    codex = lib.hm.dag.entryAfter [ "writeBoundary" "linkGeneration" ] ''
      codex=${home}/.local/bin/codex
      if [[ ! -x $codex ]]; then
        run env CODEX_NON_INTERACTIVE=1 PATH=${installerPath} \
          sh -c 'curl -fsSL https://chatgpt.com/codex/install.sh | sh'
      fi
      completions=${home}/.local/share/bash-completion/completions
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
      config=${home}/.codex/config.toml
      run mkdir -p ${home}/.codex
      if [[ ! -f $config ]]; then
        run install -m 644 ${./files/codex/config.toml} "$config"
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
      if [[ ! -d ${home}/.codex/rules ]]; then
        run env PATH=/usr/bin:/bin \
          GIT_SSH_COMMAND="/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes -o ConnectTimeout=15" \
          ${pkgs.coreutils}/bin/timeout 120 \
          ${pkgs.git}/bin/git clone ${lib.escapeShellArg profile.codexRulesRepository} ${home}/.codex/rules \
          || warnEcho "Cannot clone the Codex rules. Check GitHub SSH access, then switch again."
      fi
    '';
  };
}
