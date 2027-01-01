{
  pkgs,
  src,
  activationPackage,
  nativeHome,
  headlessHomes,
  apps,
  homeDirectory,
  username,
  formatter,
}:
{
  home = activationPackage;
  agent-update = pkgs.runCommand "agent-update" { nativeBuildInputs = [ pkgs.jq ]; } ''
    bash ${./tests/agent-update.sh} ${apps.update.program} ${./agents.lock.json}
    touch "$out"
  '';
  agents =
    let
      pins = pkgs.lib.importJSON ./agents.lock.json;
    in
    pkgs.runCommand "agents" { } ''
      mkdir -p "$TMPDIR/home/.codex" "$TMPDIR/tmp"
      export HOME="$TMPDIR/home" TMPDIR="$TMPDIR/tmp"
      cp ${./files/codex/config.toml} "$HOME/.codex/config.toml"
      bin=${nativeHome}/home-path/bin
      test "$("$bin/codex" --version)" = "codex-cli ${pins.codex.version}"
      "$bin/claude" --version | grep -Fx '${pins.claude.version} (Claude Code)'
      "$bin/codex" features list > features
      grep -Eq '^daemon_auto_start +[^ ]+ +false' features
      package=$(dirname "$(dirname "$(readlink -f "$bin/codex")")")
      test -x "$package/bin/codex-code-mode-host"
      "$package/codex-path/rg" --version
      ${pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''"$package/codex-resources/bwrap" --version''}
      test -s ${nativeHome}/home-path/share/bash-completion/completions/codex.bash
      touch "$out"
    '';
  search-tools = pkgs.runCommand "search-tools" { } ''
    bin=${nativeHome}/home-path/bin
    "$bin/fd" --version
    "$bin/hyperfine" --version
    "$bin/ast-grep" --version

    export RIPGREP_CONFIG_PATH=${nativeHome}/home-files/.ripgreprc
    mkdir -p src/{.hidden,.git,node_modules,.venv}
    printf '  Example()\n' > src/.hidden/main.js
    for dir in .git node_modules .venv; do
      echo 'excluded example' > "src/$dir/dependency.js"
    done
    test "$("$bin/rg" --no-filename example src)" = '  Example()'
    touch "$out"
  '';
  install = pkgs.runCommand "install" { } ''
    bash ${./tests/install.sh} ${src}
    touch "$out"
  '';
  lifecycle = pkgs.runCommand "lifecycle" { } ''
    bash ${./tests/lifecycle.sh} ${apps.switch.program} ${apps.update.program} ${apps.upgrade.program} ${pkgs.stdenv.hostPlatform.system}
    touch "$out"
  '';
  # Both profiles can build successfully even when Windows links leak into native homes.
  profiles = pkgs.runCommand "profiles" { } (
    ''
      native=${nativeHome}/home-files
      readGit() { ${pkgs.git}/bin/git config --file "$native/.config/git/config" "$1"; }
      test "$(readGit gpg.format)" = ssh
      test "$(readGit commit.gpgsign)" = true
      test "$(readGit include.path)" = '~/.config/git/identities.gitconfig'
      if [[ ${pkgs.stdenv.hostPlatform.system} == aarch64-darwin ]]; then
        socket='~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock'
        test "$(readGit gpg.ssh.program)" = /Applications/1Password.app/Contents/MacOS/op-ssh-sign
      else
        socket='~/.1password/agent.sock'
        test "$(readGit gpg.ssh.program)" = /opt/1Password/op-ssh-sign
      fi
      test "$(readGit core.sshCommand)" = "${pkgs.openssh}/bin/ssh -o 'IdentityAgent=\"$socket\"'"
      grep -Fq "$socket" ${nativeHome}/activate
      test "$(readGit merge.mergiraf.name)" = mergiraf
      grep -q 'merge=mergiraf' "$native/.config/git/attributes"
      cmp ${./files/git/.gitcommit} "$native/.config/git/.gitcommit"
      test ! -e "$native/.gitconfig"
      if grep -Eq '/mnt/c/|wsl-rootfs' ${nativeHome}/activate; then exit 1; fi
    ''
    + pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      wsl=${activationPackage}/home-files
      readWslGit() { ${pkgs.git}/bin/git config --file "$wsl/.config/git/config" "$1"; }
      test "$(readWslGit gpg.ssh.program)" = op-ssh-sign-wsl.exe
      test "$(readWslGit include.path)" = /mnt/c/Users/${username}/.config/git/identities.gitconfig
      test "$(readWslGit core.sshCommand)" = /mnt/c/Windows/System32/OpenSSH/ssh.exe
      test "$(readWslGit commit.gpgsign)" = true
      test "$(readWslGit merge.mergiraf.name)" = mergiraf
      grep -q 'merge=mergiraf' "$wsl/.config/git/attributes"
      # Only this rule creates the directory that TMPDIR names.
      grep -Fxq 'd ${homeDirectory}/.local/state/wsl-rootfs/tmp 0700 - - 7d' "$wsl/.config/user-tmpfiles.d/home-manager.conf"
      cmp ${./files/git/.gitcommit} "$wsl/.config/git/.gitcommit"
      test ! -e "$wsl/.gitconfig"
      grep -q '/mnt/c/Windows/System32/OpenSSH/ssh.exe' ${activationPackage}/activate
    ''
    + ''
      touch "$out"
    ''
  );
  # Compare with the source, so a failure shows the exact drift.
  format = pkgs.runCommand "format" { } ''
    cp -r ${src} tree
    chmod -R u+w tree
    (cd tree && ${pkgs.lib.getExe formatter} --no-cache)
    diff -ru ${src} tree
    touch "$out"
  '';
  # Home Manager's part of the activation script has ShellCheck warnings, so only errors fail.
  lint =
    pkgs.runCommand "lint"
      {
        nativeBuildInputs = with pkgs; [
          statix
          deadnix
          shellcheck
          remarshal
          jq
        ];
      }
      ''
        cd ${src}
        statix check .
        shellcheck install.sh nix/*.sh nix/files/*.sh nix/tests/*.sh .github/scripts/*.sh
        deadnix --fail .
        shellcheck --shell bash --severity error ${activationPackage}/activate
        toml2json nix/files/codex/config.toml >/dev/null
        jq -se 'length == 1 and (.[0] | type) == "object"' nix/files/claude/settings.json >/dev/null
        touch "$out"
      '';
  shell-path = pkgs.runCommand "shell-path" { nativeBuildInputs = [ pkgs.bashInteractive ]; } ''
    bash ${./tests/shell-path.sh} ${activationPackage}/home-files/.bashrc ${homeDirectory}/.nix-profile/bin
    touch "$out"
  '';
  ensure-link = pkgs.runCommand "ensure-link" { } ''
    bash ${./tests/ensure-link.sh} ${./files/ensure-link.sh}
    touch "$out"
  '';
  split-patched-findings =
    pkgs.runCommand "split-patched-findings" { nativeBuildInputs = [ pkgs.jq ]; }
      ''
        bash ${./tests/split-patched-findings.sh} ${../.github/scripts/split-patched-findings.jq}
        touch "$out"
      '';
}
// pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
  cloud-init = pkgs.runCommand "cloud-init" { nativeBuildInputs = [ pkgs.cloud-init ]; } ''
    for file in ${../cloud-init}/*.yaml; do
      cloud-init schema --config-file "$file"
    done
    touch "$out"
  '';
}
// pkgs.lib.mapAttrs (
  name: generation:
  pkgs.runCommand name { } ''
    files=${generation}/home-files
    test "$(cat "$files/.config/home-manager-profile")" = "${name}"
    test -x ${generation}/home-path/bin/op
    test -x ${generation}/home-path/bin/ssh
    test ! -e ${generation}/home-path/bin/1password-mcp
    test ! -e "$files/.gitconfig"
    gitConfig="$files/.config/git/config"
    test "$(${pkgs.git}/bin/git config --file "$gitConfig" include.path)" = '~/.config/git/identities.gitconfig'
    test "$(${pkgs.git}/bin/git config --file "$gitConfig" merge.mergiraf.name)" = mergiraf
    grep -q 'merge=mergiraf' "$files/.config/git/attributes"
    ${pkgs.git}/bin/git --no-pager config --file "$gitConfig" --list --name-only > keys
    if grep -Eq '^(core\.(sshcommand|editor)|commit\.gpgsign|gpg\.ssh\.program|diff\.(tool|guitool))$' keys; then
      exit 1
    fi
    test ! -L "$files/.codex/config.toml"
    ${pkgs.remarshal}/bin/toml2json ${generation}/codex-headless.toml > codex.json
    ${pkgs.jq}/bin/jq -e '.plugins["1password@1password"].enabled == false' codex.json
    if grep -Eq 'IdentityAgent|/mnt/c/|op-ssh-sign' ${generation}/activate; then exit 1; fi
    if grep -Fq /mnt/c/ "$gitConfig"; then exit 1; fi
    touch "$out"
  ''
) headlessHomes
