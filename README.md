---
title: WSL development environment
platform: Ubuntu 26.04 on WSL2, x86_64
---

# WSL development environment

This Nix flake installs my development environment on a new Ubuntu WSL2 instance.
Home Manager applies the full environment.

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
9. Run `claude` and log in.
10. Run `codex` and log in.

If the switch stops, fix the reported problem and run it again.
After the first switch, `home-manager switch -b pre-hm --impure` works from any directory, because `~/.config/home-manager` is the Home Manager default.
Keep the clone after the installation.
The links for the agent instructions point into the clone.
The first switch compiles all cargo tools, so it takes a long time.
Nix reads only files that Git tracks, so run `git add` on new files before a switch.

## Maintain the checkout

Run these commands from the checkout.

| Command                         | Action                                                                     |
| ------------------------------- | -------------------------------------------------------------------------- |
| `nix fmt`                       | Format the source files.                                                   |
| `nix flake check`               | Build and check the Home Manager generation.                               |
| `nix run .#switch`              | Apply the configuration for the current account.                           |
| `nix run .#switch -- --upgrade` | Apply the configuration and upgrade the tools that activation installs.    |
| `nix run .#update-artifacts`    | Verify the release downloads and update the artifact pins.                 |
| `nix run .#update`              | Update the flake inputs and the verified release pins.                     |
| `nix run .#upgrade`             | Update the pins, apply the configuration, and upgrade the installed tools. |

## How the parts fit

```mermaid
flowchart LR
  installer[Official Nix installer] --> hm[home-manager switch]
  hm --> pkgs[Nixpkgs packages]
  hm --> rustup[rustup installs the default Rust toolchain]
  hm --> cargo[cargo install: latest crates]
  hm --> claude[Claude Code native installer and settings]
  hm --> codex[Pinned Codex release and config]
  hm --> rtk[Official rtk installer]
  hm --> uv[Official uv installer]
  uv --> python[uv installs the latest CPython]
  hm --> pnpm[pnpm installs the latest Node]
  hm --> links[Links to Windows settings]
  hm --> rules[Clone of the Codex rules]
```

## Sources of data

- [Clone location and rules repository ](nix/profile.json)
- [Agent instructions for Claude Code and Codex ](nix/files/agents/AGENTS.md)
- [Claude Code managed settings ](nix/files/claude/settings.json) and [Codex managed config ](nix/files/codex/config.toml)
- [Nix packages ](nix/packages.nix)
- [Default Rust toolchain and components ](nix/rust-toolchain.toml)
- [Cargo tools ](nix/cargo-tools.json)
- [Release binaries that Nixpkgs and crates.io do not have ](nix/artifacts.json)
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

| Tool area                                          | Owner                                                                | Version policy                            |
| -------------------------------------------------- | -------------------------------------------------------------------- | ----------------------------------------- |
| Default Rust toolchain                             | rustup from Nixpkgs, during activation                               | Latest stable on each upgrade             |
| Other installed Rust toolchains                    | `rustup update` during activation                                    | Latest on each upgrade                    |
| Project Rust toolchains                            | rustup, from each project's `rust-toolchain.toml`                    | Project choice                            |
| LLVM and other CLIs                                | Nixpkgs unstable                                                     | Latest at the lock time                   |
| pnpm                                               | GitHub release archive, through Home Manager                         | Latest verified release pin               |
| Compiler, pkg-config, and OpenSSL for crate builds | Nixpkgs unstable                                                     | Latest at the lock time                   |
| Rust CLI tools where Nixpkgs has the latest crate  | Nixpkgs unstable                                                     | Latest at the lock time                   |
| Other Rust CLI tools                               | `cargo install` during activation                                    | Latest on each upgrade                    |
| uv                                                 | Official installer, then `uv self update`                            | Latest on each upgrade                    |
| uv tools                                           | `uv tool upgrade --all` during activation                            | Latest release older than the minimum age |
| pnpm global packages                               | `pnpm update --global --latest` during activation                    | Latest release older than the minimum age |
| rtk                                                | Official installer from the release tag, when a newer release exists | Latest on each upgrade                    |
| Claude Code                                        | Native installer once, then its own updates                          | Latest                                    |
| Codex                                              | OpenAI release archive, through Home Manager                         | Latest verified release pin               |
| Python runtimes                                    | uv during activation                                                 | Latest stable CPython                     |
| Node                                               | pnpm during activation                                               | Latest stable release                     |
| Shared Git config, identities, and commit template | Windows `~/.config/git`, through a directory link                    | Not applicable                            |
| WSL-only Git overrides                             | [WSL gitconfig](nix/files/git/wsl.gitconfig) as `~/.gitconfig`       | Not applicable                            |
| AWS and Azure                                      | Windows `~/.aws` and `~/.azure`, through links                       | Not applicable                            |
| Docker                                             | Windows Docker Desktop integration                                   | Not applicable                            |

Each release pin has a SHA-256 digest.
Cosign checks the release signature or build attestation against the public Sigstore trust root.
The verification uses public release data.
The minimum release age is `minimumReleaseAgeDays` in [the profile](nix/profile.json).
If an upgrade of a pnpm package, Node.js, uv, or a uv tool fails, activation reports the failure and continues.
It keeps new releases of uv tools and pnpm global packages out for that time, because the community finds most malicious releases within days.
The delay covers only the Python and Node ecosystems, because they have the highest risk of malicious releases.
A switch installs only the missing tools, so it needs no network for the installed ones.
An upgrade (`HM_UPGRADE=1` during activation) also moves the cargo tools, rustup toolchains, uv, Python, Node, and rtk to their latest versions without a lock.
Thus two upgrades at different times can install different versions.
A change to the crate build tools from Nix makes the next switch rebuild all cargo tools.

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

The first switch copies the Codex config with its comments.
A later switch rewrites the Codex config only when the merge changes a value.
That rewrite drops the comments, but the managed file keeps them.
Login credentials stay in `~/.claude` and `~/.codex` and never enter the repository.

Do not put credentials in the Nix files.
The Nix store gives read access to all local users.
