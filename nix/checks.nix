{
  pkgs,
  src,
  activationPackage,
  nativeHome,
  homeDirectory,
}:
{
  home = activationPackage;
  deploy = pkgs.runCommand "deploy" { } ''
    bash ${./tests/deploy.sh} ${src}
    touch "$out"
  '';
  # Both profiles can build successfully even when Windows links leak into native homes.
  profiles = pkgs.runCommand "profiles" { } (
    ''
      native=${nativeHome}/home-files
      # Check the effective settings with Git, including quoting of the macOS socket.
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
      cmp ${./files/git/.gitcommit} "$native/.config/git/.gitcommit"
      test ! -e "$native/.gitconfig"
      test ! -e "$native/.ssh/sshd_config"
      if grep -Eq '/mnt/c/|wsl-rootfs' ${nativeHome}/activate; then exit 1; fi
    ''
    + pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      wsl=${activationPackage}/home-files
      cmp ${./files/git/wsl.gitconfig} "$wsl/.gitconfig"
      test "$(${pkgs.git}/bin/git config --file "$wsl/.gitconfig" gpg.ssh.program)" = op-ssh-sign-wsl.exe
      cmp ${./files/sshd_config} "$wsl/.ssh/sshd_config"
      test ! -e "$wsl/.config/git/config"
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
        shellcheck deploy.sh nix/tests/deploy.sh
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
