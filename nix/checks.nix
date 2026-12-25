{
  pkgs,
  src,
  vcs,
  testVcs,
  testHome,
  activationPackage,
  nativeHome,
  headlessHomes,
  apps,
  homeDirectory,
}:
let
  defaultInclude =
    fallback:
    if vcs.enable then (builtins.head vcs.git.includes).path else "${fallback}/identities.gitconfig";
in
{
  github =
    let
      wrapper = import ./gh.nix {
        inherit pkgs;
        vcs = testVcs;
        op = "op.exe";
        gh = "test-gh";
      };
    in
    pkgs.runCommand "github-auth" { } ''
      export HOME="$TMPDIR"
      ${testHome.home.path}/bin/gh --version
      test -s ${testHome.home.path}/share/bash-completion/completions/gh.bash
      bash ${./tests/gh.sh} ${wrapper}/bin/gh
      touch "$out"
    '';
  provision =
    pkgs.runCommand "provision-test"
      {
        nativeBuildInputs = [
          pkgs.git
          pkgs.openssh
          pkgs.python3
        ];
        fixture = pkgs.writeText "test-vcs.json" (builtins.toJSON (testVcs.public // { enable = true; }));
      }
      ''
        bash ${./tests/provision.sh} ${apps.provision.program} ${./provision.py} ${
          testHome.xdg.configFile."git/config".source
        } ${pkgs.stdenv.hostPlatform.system}
        touch "$out"
      '';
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
      bin=${nativeHome}/home-path/bin
      test -x "$bin/op"
      test -x "$bin/1password-mcp"
      ${pkgs.remarshal}/bin/toml2json ${./files/codex/config.toml} | ${pkgs.jq}/bin/jq -e '
        .cli_auth_credentials_store == "keyring" and .mcp_oauth_credentials_store == "keyring"'
      # Check the effective settings with Git, including quoting of the macOS socket.
      readGit() { ${pkgs.git}/bin/git config --file "$native/.config/git/config" "$1"; }
      test "$(readGit gpg.format)" = ssh
      test "$(readGit commit.gpgsign)" = true
      test "$(readGit include.path)" = ${pkgs.lib.escapeShellArg (defaultInclude "~/.config/git")}
      if [[ ${pkgs.stdenv.hostPlatform.system} == aarch64-darwin ]]; then
        socket='~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock'
        test "$(readGit gpg.ssh.program)" = "${homeDirectory}/Applications/Home Manager Apps/1Password.app/Contents/MacOS/op-ssh-sign"
        test -x ${nativeHome}/home-path/Applications/1Password.app/Contents/MacOS/op-ssh-sign
      else
        socket='~/.1password/agent.sock'
        test "$(readGit gpg.ssh.program)" = ${pkgs._1password-gui}/bin/op-ssh-sign
        test -x "$bin/op-ssh-sign"
        test -x "$bin/1password"
      fi
      test "$(readGit core.sshCommand)" = "${pkgs.openssh}/bin/ssh -o 'IdentityAgent=\"$socket\"'"
      grep -Fq "$socket" ${nativeHome}/activate
      cmp ${./files/git/.gitcommit} "$native/.config/git/.gitcommit"
      test ! -e "$native/.gitconfig"
      test ! -e "$native/.ssh/sshd_config"
      if grep -Eq '/mnt/c/|wsl-rootfs' ${nativeHome}/activate; then exit 1; fi
    ''
    + pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      wsl=${activationPackage}/home-files
      readWslGit() { ${pkgs.git}/bin/git config --file "$wsl/.config/git/config" "$1"; }
      test "$(readWslGit gpg.ssh.program)" = op-ssh-sign-wsl.exe
      test "$(readWslGit include.path)" = ${pkgs.lib.escapeShellArg (defaultInclude "/mnt/c/Users/me/.config/git")}
      test "$(readWslGit core.sshCommand)" = /mnt/c/Windows/System32/OpenSSH/ssh.exe
      test "$(readWslGit commit.gpgsign)" = true
      test "$(readWslGit merge.mergiraf.name)" = mergiraf
      grep -q 'merge=mergiraf' "$wsl/.config/git/attributes"
      cmp ${./files/sshd_config} "$wsl/.ssh/sshd_config"
      cmp ${./files/git/.gitcommit} "$wsl/.config/git/.gitcommit"
      test ! -e "$wsl/.gitconfig"
      grep -q '/mnt/c/Windows/System32/OpenSSH/ssh.exe' ${activationPackage}/activate
    ''
    + ''
      touch "$out"
    ''
  );
  # Home Manager's part of the activation script has ShellCheck warnings, so only errors fail.
  lint =
    pkgs.runCommand "lint"
      {
        nativeBuildInputs = with pkgs; [
          findutils
          nixfmt
          statix
          deadnix
          shellcheck
          remarshal
          jq
        ];
      }
      ''
        cd ${src}
        find . -name "*.nix" -exec nixfmt --check {} +
        statix check .
        shellcheck install.sh nix/update.sh nix/tests/*.sh nix/files/migrate-git.sh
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
  migrate-git = pkgs.runCommand "migrate-git" { } ''
    bash ${./tests/migrate-git.sh} ${./files/migrate-git.sh}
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
  wsl-keyring = pkgs.runCommand "wsl-keyring" { } ''
    ${pkgs.dbus}/bin/dbus-run-session --dbus-daemon=${pkgs.dbus}/bin/dbus-daemon --config-file=${pkgs.dbus}/share/dbus-1/session.conf -- \
      bash ${./tests/keyring.sh} ${apps.unlock.program} ${pkgs.stdenv.hostPlatform.system} ${nativeHome}/home-path/bin/codex ${./files/codex/config.toml}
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
    test ! -e ${generation}/home-path/bin/1password
    test ! -e ${generation}/home-path/Applications/1Password.app
    test ! -L "$files/.local/bin/1password-mcp"
    test ! -e "$files/.gitconfig"
    gitConfig="$files/.config/git/config"
    readGit() { ${pkgs.git}/bin/git config --file "$gitConfig" "$1"; }
    ${pkgs.git}/bin/git --no-pager config --file "$gitConfig" --list --name-only > keys
    if grep -Eq '^(core.editor|diff\.(tool|guitool))$' keys; then exit 1; fi
    if [[ ${name} == *-wsl2-headless ]]; then
      test "$(readGit include.path)" = ${pkgs.lib.escapeShellArg (defaultInclude "/mnt/c/Users/me/.config/git")}
      test "$(readGit core.sshCommand)" = /mnt/c/Windows/System32/OpenSSH/ssh.exe
      test "$(readGit gpg.ssh.program)" = op-ssh-sign-wsl.exe
      test "$(readGit commit.gpgsign)" = true
      test ! -e ${generation}/codex-headless.toml
      grep -Fq 'nix/files/codex/config.toml' ${generation}/activate
    else
      test "$(readGit include.path)" = ${pkgs.lib.escapeShellArg (defaultInclude "~/.config/git")}
      if grep -Eq '^(core.sshcommand|commit.gpgsign|gpg.ssh.program)$' keys; then exit 1; fi
      if grep -Eq 'IdentityAgent|ssh[.]exe|op-ssh-sign' ${generation}/activate; then exit 1; fi
      if grep -Fq /mnt/c/ "$gitConfig"; then exit 1; fi
      ${pkgs.remarshal}/bin/toml2json ${generation}/codex-headless.toml > codex.json
      ${pkgs.jq}/bin/jq -e '.plugins["1password@1password"].enabled == false and
        .cli_auth_credentials_store == "file" and .mcp_oauth_credentials_store == "file"' codex.json
      export HOME="$TMPDIR/home" DBUS_SESSION_BUS_ADDRESS="unix:path=$TMPDIR/no-session-bus"
      mkdir -m 700 -p "$HOME/.codex"
      cp ${generation}/codex-headless.toml "$HOME/.codex/config.toml"
      printf 'synthetic-test-only' | ${generation}/home-path/bin/codex login --with-api-key
      test -s "$HOME/.codex/auth.json"
      test "$(stat -c %a "$HOME/.codex/auth.json")" = 600
    fi
    touch "$out"
  ''
) headlessHomes
