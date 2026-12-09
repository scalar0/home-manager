---
title: WSL development environment
platform: Ubuntu 26.04 on WSL2, x86_64
---

# WSL development environment

Home Manager configures the Ubuntu WSL2 host and installs tools for maintenance and standalone tasks.
Each project supplies its development tools through its flake.

## Install

1. Create the WSL instance with any Linux account.
   The flake reads the account from `$USER` and `$HOME`.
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
5. Clone this repository with HTTPS into `~/.config/home-manager`, and go into it.
   This path must match `repositoryPath` in [the profile](nix/profile.json).
6. Apply the configuration with the locked Home Manager.
   Run `nix --extra-experimental-features 'nix-command flakes' run .#switch`.
   After this switch, Home Manager enables the features in `~/.config/nix/nix.conf`.
7. Open a new shell.
8. Run `gh auth login`.
9. Run `codex` and log in.

If the switch stops, fix the reported problem and run it again.
After the first switch, `home-manager switch -b pre-hm --impure` works from any directory, because `~/.config/home-manager` is the Home Manager default.
Keep the clone after the installation.
The links for the agent instructions point into the clone.
Nix reads only files that Git tracks, so run `git add` on new files before a switch.

## Maintain the checkout

Run these commands from the checkout.

| Command                         | Action                                                                             |
| ------------------------------- | ---------------------------------------------------------------------------------- |
| `nix fmt`                       | Format the source files.                                                           |
| `nix flake check`               | Build and check the Home Manager generation.                                       |
| `nix run .#switch`              | Apply the configuration for the current account.                                   |
| `nix run .#switch -- --upgrade` | Apply the configuration and upgrade Python and uv tools.                           |
| `nix run .#update`              | Update the flake inputs.                                                           |
| `nix run .#upgrade`             | Update the flake inputs, apply the configuration, and upgrade the installed tools. |

## How the parts fit

```mermaid
flowchart LR
  installer[Official Nix installer] --> hm[home-manager switch]
  hm --> pkgs[Nixpkgs packages]
  hm --> claude[Claude Code settings]
  hm --> codex[Codex from Nixpkgs and managed config]
  pkgs --> rtk[rtk]
  pkgs --> uv[uv]
  uv --> python[uv installs the latest CPython]
  hm --> links[Links to Windows settings]
  hm --> rules[Clone of the Codex rules]
```

## Sources of data

- [Clone location and rules repository ](nix/profile.json)
- [Agent instructions for Claude Code and Codex ](nix/files/agents/AGENTS.md)
- [Claude Code managed settings ](nix/files/claude/settings.json) and [Codex managed config ](nix/files/codex/config.toml)
- [Nix packages ](nix/packages.nix)
- [Nixpkgs and Home Manager revisions ](flake.lock)
- [Base settings and dotfiles ](nix/home.nix), [one module for each area ](nix/modules), [shared values ](nix/env.nix), and [files](nix/files)
- [Nix lint rules ](statix.toml)
- [Git config for Windows and WSL ](nix/files/git)

## Git config

Windows and WSL share one Git config.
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

- [Field documentation ](schemas)

### Project Git hooks

Each repository owns its Git hooks.
To use a tracked hook directory, set `core.hooksPath` in that repository's local Git config.
A repository can use the [Perl commit-message validator](nix/files/git-hooks/commit-msg/main.pl) in its own hook.

## Ownership of tools

| Tool area                                          | Owner                                                          | Version policy                            |
| -------------------------------------------------- | -------------------------------------------------------------- | ----------------------------------------- |
| Host command-line tools                            | [Home Manager package list](nix/packages.nix)                  | Nixpkgs lock                              |
| Tools for this checkout                            | [Flake apps, checks, and formatter](flake.nix)                 | Nixpkgs lock                              |
| Project build tools, runtimes, and linters         | Each project's flake and toolchain configuration               | Project choice                            |
| uv tools                                           | `uv tool upgrade --all` during activation                      | Latest release older than the minimum age |
| uv, rtk, and Codex                                 | Nixpkgs, through Home Manager                                  | Nixpkgs lock                              |
| Python runtimes                                    | uv during activation                                           | Latest stable CPython                     |
| Shared Git config, identities, and commit template | Windows `~/.config/git`, through a directory link              | Not applicable                            |
| WSL-only Git overrides                             | [WSL gitconfig](nix/files/git/wsl.gitconfig) as `~/.gitconfig` | Not applicable                            |
| AWS and Azure                                      | Linux by default, with optional Windows directory links        | Not applicable                            |
| Docker                                             | Windows Docker Desktop integration                             | Not applicable                            |

The minimum release age is `minimumReleaseAgeDays` in [the profile](nix/profile.json).
An upgrade updates the default Python runtime and the installed uv tools.
Activation reports uv tool upgrade failures and continues.

Enter a project's development shell with `nix develop`.
For a one-off command, use `nix shell nixpkgs#<package>`.

## Supply-chain checks

The pull request workflow compares vulnerability findings when `flake.nix`, `flake.lock`, or a file under `nix/` changes.
The daily scan reports current findings on the default branch and fails for high or critical findings.

## Windows cloud settings

Set `linkWindowsCloudCredentials` to `true` in [the profile](nix/profile.json) to share Windows AWS and Azure directories with WSL.
When the setting is off, activation removes only links that match the Windows directories it manages.

## Agent settings

Claude Code and Codex share one [instruction file](nix/files/agents/AGENTS.md).
Home Manager links `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md` to that file in the clone.
Thus edits from either agent land in Git.

Both agents write their own settings files, so these files stay real files and not links.
Each switch merges a managed file into the agent file.
The managed keys win.
The agent keeps the keys that the managed file does not set.

| Agent file                | Managed file                                           | Keys that the agent owns                                      |
| ------------------------- | ------------------------------------------------------ | ------------------------------------------------------------- |
| `~/.claude/settings.json` | [Claude Code settings](nix/files/claude/settings.json) | `model`                                                       |
| `~/.codex/config.toml`    | [Codex config](nix/files/codex/config.toml)            | `[hooks.state]`, `[tui.model_availability_nux]`, `[projects]` |

The first switch copies the Codex config with its comments and adds cloud credential deny rules.
A later switch rewrites the Codex config only when the merge changes a value.
That rewrite drops the comments, but the managed file keeps them.
Activation writes agent settings through private temporary files and gives each settings file mode `0600`.
The default Codex permission profile denies sandboxed reads of both the Linux and Windows AWS and Azure directories.
Activation replaces the old Codex sandbox settings with this permission profile.
Login credentials stay in `~/.claude` and `~/.codex` and never enter the repository.

Do not put credentials in the Nix files.
The Nix store gives read access to all local users.
