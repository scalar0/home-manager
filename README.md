---
title: WSL development environment
platform: Ubuntu 26.04 on WSL2, x86_64
---

# WSL development environment

Home Manager configures the Ubuntu WSL2 host and installs tools for maintenance and standalone tasks.
Each project supplies its development tools through its flake.

## Install

1. Create the WSL instance with a Linux account.
2. Enable systemd in `/etc/wsl.conf`, then restart the instance.
3. Install Nix with the official installer.

    ```bash
    (
      set -eu
      installer=$(mktemp)
      trap 'rm -f -- "$installer"' EXIT
      curl --proto '=https' --tlsv1.2 -fsSL --output "$installer" https://nixos.org/nix/install
      sh "$installer" --daemon --yes
    )
    ```

4. Open a new shell.
   Run `nix --version` to check the installation.
5. Clone this repository with HTTPS into `~/.config/home-manager`.
   Go into the checkout.
6. Apply the configuration with the locked Home Manager.
   Run `nix --extra-experimental-features 'nix-command flakes' run .#switch`.
   After this switch, Home Manager enables the features in `~/.config/nix/nix.conf`.
7. Open a new shell.
8. Run `gh auth login`.
9. Run `codex` and log in.
10. Run `claude`.
    Sign in when prompted.

The switch app reads `$USER` and `$HOME` to select the account and checkout.
After the first switch, `home-manager switch -b pre-hm --impure` works from any directory.
Keep the clone after the installation.
The links for the agent instructions and settings point into the clone.
Nix reads only files that Git tracks, so run `git add` on new files before a switch.

## Maintain the checkout

Run these commands from the checkout.

| Command                         | Action                                                                               |
| ------------------------------- | ------------------------------------------------------------------------------------ |
| `nix fmt`                       | Format the source files.                                                             |
| `nix flake check`               | Build and check the Home Manager generation.                                         |
| `nix run .#switch`              | Apply the configuration for the current account.                                     |
| `nix run .#switch -- --upgrade` | Apply the configuration and upgrade Claude Code and Codex.                           |
| `nix run .#update`              | Update the flake inputs.                                                             |
| `nix run .#upgrade`             | Update the flake inputs, apply the configuration, and upgrade Claude Code and Codex. |

## How the parts fit

```mermaid
flowchart LR
  installer[Official Nix installer] --> hm[home-manager switch]
  hm --> pkgs[Nixpkgs packages]
  hm --> claude[Anthropic Claude Code installer and settings link]
  hm --> codex[OpenAI Codex installer and config link]
  pkgs --> rtk[rtk]
  pkgs --> uv[uv]
  hm --> links[Link to the Windows Git directory]
  hm --> rules[Clone of the Codex rules]
```

## Sources of data

- [Account and checkout path ](flake.nix) and [Codex rules repository ](nix/modules/agents.nix)
- [Agent instructions for Claude Code and Codex ](nix/files/agents/AGENTS.md)
- [Claude Code settings ](nix/files/claude/settings.json) and [Codex config ](nix/files/codex/config.toml)
- [Nix packages](nix/packages.nix) and [Bazel and Aspect launchers](nix/launchers.nix)
- [Claude Code and Codex installers](nix/installers.nix)
- [Maintenance apps](nix/apps.nix), [checks](nix/checks.nix), and [formatter](nix/formatter.nix)
- [Nixpkgs and Home Manager revisions ](flake.lock)
- [Base settings and dotfiles ](nix/home.nix), [one module for each area ](nix/modules), [shared values ](nix/env.nix), and [files](nix/files)
- [Nix lint rules ](statix.toml)
- [Git config for Windows and WSL ](nix/files/git)

## Git config

Windows and WSL share one Git config.
Home Manager links `~/.config/git` to `/mnt/c/Users/me/.config/git`.
Each system adds its own overrides file, which Git reads last.

| File in [nix/files/git](nix/files/git) | Live file                                                                  | Installed by this repository          |
| -------------------------------------- | -------------------------------------------------------------------------- | ------------------------------------- |
| `config`                               | Windows `~/.config/git/config`, which WSL reads through the directory link | No. Copy changes to Windows yourself. |
| `.gitcommit`                           | Windows `~/.config/git/.gitcommit`                                         | No. Copy changes to Windows yourself. |
| `windows.gitconfig`                    | Windows `~/.gitconfig`                                                     | No. Copy changes to Windows yourself. |
| `wsl.gitconfig`                        | WSL `~/.gitconfig`                                                         | Yes, Home Manager links it.           |

The repository does not store `identities.gitconfig`, `gh.gitconfig`, or `gh.scalar0.gitconfig`.
They name private accounts and hold the emails and signing keys.
They stay only in the Windows `~/.config/git` directory.

### Project Git hooks

Each repository owns its Git hooks.
To use a tracked hook directory, set `core.hooksPath` in that repository's local Git config.
A repository can use the [Perl commit-message validator](nix/files/git/commit-msg.pl) in its own hook.

## Ownership of tools

| Tool area                                          | Owner                                                          | Version policy              |
| -------------------------------------------------- | -------------------------------------------------------------- | --------------------------- |
| Host command-line tools                            | [Home Manager package list](nix/packages.nix)                  | Nixpkgs lock                |
| Tools for this checkout                            | [Flake apps, checks, and formatter](flake.nix)                 | Nixpkgs lock                |
| Project build tools, runtimes, and linters         | Each project's flake and toolchain configuration               | Project choice              |
| Claude Code                                        | Anthropic native installer and `claude update`                 | Claude Code release channel |
| Codex                                              | OpenAI standalone installer during activation                  | Latest stable Codex         |
| Python runtimes and tools                          | Each project's configuration                                   | Project choice              |
| Shared Git config, identities, and commit template | Windows `~/.config/git`, through a directory link              | Not applicable              |
| WSL-only Git overrides                             | [WSL gitconfig](nix/files/git/wsl.gitconfig) as `~/.gitconfig` | Not applicable              |
| AWS and Azure                                      | WSL keeps its own settings and credentials                     | Not applicable              |
| Docker                                             | Windows Docker Desktop integration                             | Not applicable              |

Home Manager runs the Claude Code installer when `~/.local/bin/claude` is missing.
An upgrade runs `claude update` on an existing installation. [Anthropic installation guide](https://code.claude.com/docs/en/setup)
Home Manager runs the Codex installer when `~/.local/bin/codex` is missing or when you request an upgrade. [OpenAI installation guide](https://github.com/openai/codex#installing-and-running-codex-cli)
Bash loads completions from this executable when you first use Codex completion in a shell.

Enter a project's development shell with `nix develop`.
For a one-off command, use `nix shell nixpkgs#<package>`.

## SSH server

Ubuntu supplies the SSH server as a system service.
Home Manager links `~/.ssh/sshd_config` to the [server settings](nix/files/sshd_config), which set port 2222 and permit only public keys.
Run these steps once, after a switch.

1. Run `sudo apt install openssh-server`.
2. Run `sudo ln -s "$HOME/.ssh/sshd_config" /etc/ssh/sshd_config.d/10-home-manager.conf`.
3. Run `sudo sshd -t` to check the configuration.
4. Run `sudo systemctl daemon-reload`.
5. Run `sudo systemctl enable ssh.socket`.
6. Run `sudo systemctl restart ssh.socket`.

Add your public keys to `~/.ssh/authorized_keys`, which Home Manager does not manage.
After a change to the server settings, do the switch, then do steps 3, 4, and 6 again.

## Supply-chain checks

The scanner catalogs Nix packages in the Home Manager generation.
The pull request workflow compares vulnerability findings when `flake.nix`, `flake.lock`, or a file under `nix/` changes.
The daily scan reports current findings on the default branch and fails for high or critical findings.
Read scan results in the workflow summary.
Merge dependency updates manually.

## Agent settings

Claude Code and Codex share one [instruction file](nix/files/agents/AGENTS.md).
Home Manager links `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md` to that file in the clone.

Activation links both settings files directly to their writable checkout files.
Local edits and CLI migrations appear in the Git diff.

| Agent file                | Checkout file                                          |
| ------------------------- | ------------------------------------------------------ |
| `~/.claude/settings.json` | [Claude Code settings](nix/files/claude/settings.json) |
| `~/.codex/config.toml`    | [Codex config](nix/files/codex/config.toml)            |

On the first switch with these links, activation backs up the old settings files with the `.pre-hm` suffix.
The default Codex permission profile denies sandboxed reads of both the Linux and Windows AWS and Azure directories.
If the Windows profile path differs, update the two Windows deny rules in [the Codex config](nix/files/codex/config.toml).
The Codex shell environment policy excludes inherited `AWS_*` and `AZURE_*` variables.
Login credentials stay in `~/.claude` and `~/.codex` and never enter the repository.

Keep credentials out of tracked settings and Nix files.
The Nix store gives read access to all local users.
