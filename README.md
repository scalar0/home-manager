---
title: Home Manager for Linux, macOS and WSL2
---

# Home Manager for Linux, macOS and WSL2

[install.sh](install.sh) installs Nix if needed and applies the locked Home Manager configuration for your account.
The profiles share Bash, command-line tools, Git settings, Claude Code and Codex.
Each project supplies its development tools through its flake.
For hosts without root access, such as Codex Cloud, see [Portable tools](#portable-tools).

## Install once

Review [install.sh](install.sh), then run one of these commands as your regular user.

### Desktop with 1Password

```bash
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh | bash
```

### Headless

```bash
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh | bash -s -- --headless
```

### Setup steps

If you already have the checkout at `~/.config/home-manager`, run `./install.sh` or `./install.sh --headless` from its root.
You need Bash and curl.
Use systemd on Linux.
On WSL2, enable systemd in `/etc/wsl.conf` and restart the instance first.

1. If Nix is missing, the script runs the [official installer](https://github.com/NixOS/nix-installer).
   This requires sudo.
   To remove Nix later, run `/nix/nix-installer uninstall`.
2. If Git is missing, Nix supplies Git from the locked Nixpkgs.
   This also avoids the Apple developer tools prompt on macOS.
3. The script clones this repository over HTTPS into `~/.config/home-manager` if it is missing.
   It reuses an existing checkout without pulling changes.
4. The installer runs the Nix switch app for the selected profile.
   Home Manager records that profile in `~/.config/home-manager-profile` and configures Bash.
   Your login shell stays the same.

Use `--dry-run` to preview the first activation.
The preview still prepares Nix and the checkout, but leaves the profile unrecorded.
After activation, use the [Nix commands](#manage-the-environment) for all changes.
Home Manager backs up conflicting files with the suffix `.pre-hm`.
Keep the checkout because the agent settings link to its files.

Open a new Bash session after the switch.
Run `gh auth login`, then sign in to `codex` and `claude`.
Set up your private [Git identity](#git-config) before committing.

### New cloud VMs and WSL2 instances

[cloud-init](https://cloud-init.io) runs the installer at the first boot of Ubuntu.
Both files download the published installer from `master`.

For a cloud VM, pass [vm.yaml](cloud-init/vm.yaml) as the user data.
It applies the headless profile for the account with user ID 1000.

For WSL2, do these steps in PowerShell:

1. Copy [wsl.yaml](cloud-init/wsl.yaml) to `%USERPROFILE%\.cloud-init\Ubuntu-26.04.user-data`.
2. In the copy, replace the name `user` with your Windows account name.
3. Run `wsl --install Ubuntu-26.04`.

This applies the desktop profile.
For the headless profile, end the installer line with `| bash -s -- --headless`.
To read the log, run `sudo cat /var/log/cloud-init-output.log`.

### Headless hosts

The `--headless` flag keeps the 1Password CLI (`op`) for terminal sign-in and service accounts.
Use standard OpenSSH with local keys or a forwarded agent.
Git signing is opt-in.
The profile omits the desktop signer, the 1Password SSH socket, the Windows MCP launcher and VS Code Git settings.
It disables the desktop-only 1Password plugin in Codex.

Headless WSL2 keeps its temporary directory and cleanup timer.
It uses local Git files and Linux SSH.
It does not need a Windows home directory, Windows OpenSSH or 1Password for Windows.

## Select a profile

The installer detects the OS, CPU and WSL2, and it selects the matching profile.

| Host          | Home Manager profile |
| ------------- | -------------------- |
| Linux x86_64  | `x86_64-linux`       |
| Linux ARM64   | `aarch64-linux`      |
| Apple Silicon | `aarch64-darwin`     |
| WSL2 x86_64   | `x86_64-linux-wsl2`  |
| WSL2 ARM64    | `aarch64-linux-wsl2` |

Each profile also has a `-headless` variant, such as `x86_64-linux-wsl2-headless`.
Intel Macs and WSL1 are unsupported.

## Manage the environment

Run these commands from the checkout at `~/.config/home-manager`.
The Nix apps stop in any other directory, because the agent settings link to that checkout.
Nix reads files tracked by Git, so run `git add` on new files before a switch.

| Command                                    | Action                                                   |
| ------------------------------------------ | -------------------------------------------------------- |
| `nix run .#switch`                         | Apply the locked configuration for the saved profile.    |
| `nix run .#switch -- --dry-run`            | Preview activation without changing the saved profile.   |
| `nix run .#update`                         | Refresh both agent releases and the flake inputs.        |
| `nix run .#update -- --agents`             | Refresh both agents and leave `flake.lock` unchanged.    |
| `nix flake update`                         | Refresh only the flake inputs.                           |
| `nix run .#upgrade`                        | Refresh both locks and apply the saved profile.          |
| `nix run .#upgrade -- --agents`            | Refresh only the agent pins and apply the saved profile. |
| `nix run .#home-manager -- generations`    | List the generations for a rollback.                     |
| `nix fmt`                                  | Format the source files.                                 |
| `nix flake check`                          | Build and test the profiles for the local Nix system.    |
| `nix flake check --all-systems --no-build` | Evaluate all profiles.                                   |

To change profiles, pass a full profile name to the switch app.
For example, on x86_64 Linux run `nix run .#switch -- --profile x86_64-linux-headless`.
The next switch and upgrade reuse that choice.

## Temporary files on WSL2

`TMPDIR` is `~/.local/state/wsl-rootfs/tmp`, which is on disk.
A daily timer deletes files there that nothing read or changed for 7 days.
Keep work that you need in another directory.

## Git config

Home Manager installs the [portable settings](nix/files/git/config), [profile settings](nix/modules/git.nix) and [commit template](nix/files/git/.gitcommit) in `~/.config/git` on every host.
Git reads your existing `~/.gitconfig` last.
Git uses [Mergiraf](nix/modules/git.nix) for syntax-aware merges on every host.
The desktop config enables SSH commit signing and uses `code --wait` as the editor.
Set your identity and any signing key in `~/.config/git/identities.gitconfig` on native and headless hosts.
Desktop WSL2 reads the private Windows identity file described below.
Override the editor in `~/.gitconfig` if needed.

### 1Password authentication and signing on desktop hosts

Install the 1Password desktop app on the host and [enable its SSH agent](https://developer.1password.com/docs/ssh/agent/).
For WSL2, install it on Windows.
The `op` CLI alone cannot provide the agent or signer.
Set `user.signingKey` to the **public** SSH key from 1Password in your private identity file.
Keep the private key in 1Password.

The [Git module](nix/modules/git.nix) sets the agent and signing program for each host.
Other SSH clients keep their existing settings.
If your desktop app lives elsewhere, override `gpg.ssh.program` in your native `~/.gitconfig`.
Check the effective settings with `git config --show-origin --get core.sshCommand` and `git config --show-origin --get gpg.ssh.program`.

### Windows and desktop WSL2

Desktop WSL2 includes `identities.gitconfig` from the Windows `~/.config/git` directory to reuse your Windows identity and signing key.
The path uses your Linux account name.
If your Windows account has another name, adjust `windowsGit` in the [Git module](nix/modules/git.nix).
Use relative paths such as `gh.scalar0.gitconfig` for sibling files included by the Windows identity file.
Git resolves `~` against the Linux home when running under WSL2.
Keep all identity files private.

Windows Git remains independent.
To update it manually, copy the following three files together from [nix/files/git](nix/files/git).

| Source              | Windows destination        |
| ------------------- | -------------------------- |
| `config`            | `~/.config/git/config`     |
| `.gitcommit`        | `~/.config/git/.gitcommit` |
| `windows.gitconfig` | `~/.gitconfig`             |

### Project Git hooks

Each repository owns its Git hooks.
A repository can use the [Perl commit-message validator](nix/files/git/commit-msg.pl) in its own hook.

## Ownership of tools

| Tool area                                  | Owner                                                                         | Version policy        |
| ------------------------------------------ | ----------------------------------------------------------------------------- | --------------------- |
| Host command-line tools                    | [Home Manager package list](nix/packages.nix)                                 | Nixpkgs lock          |
| Tools for this checkout                    | [Flake apps, checks, and formatter](flake.nix)                                | Nixpkgs lock          |
| Project build tools, runtimes, and linters | Each project's flake and toolchain configuration                              | Project choice        |
| Claude Code                                | [Anthropic releases](https://downloads.claude.ai/claude-code-releases/latest) | Upstream release lock |
| Codex                                      | [OpenAI releases](https://releases.openai.com/codex/channels/latest)          | Upstream release lock |
| AWS and Azure                              | Each host keeps its own settings and credentials                              | Not applicable        |
| Docker                                     | Host installation or Docker Desktop on WSL2                                   | Not applicable        |

The [agent lock](nix/agents.lock.json) records stable releases and SHA-256 checksums for all three systems.
Switching to an earlier generation restores its CLI versions.

To review new agent releases before switching, run `nix run .#update -- --agents` and inspect `git diff -- nix/agents.lock.json`.

Enter a project's development shell with `nix develop`.
For a one-off command, use `nix shell nixpkgs#<package>`.

## Portable tools

Codex Cloud runs without root, so it cannot create `/nix`. This mode is for such hosts.
On a VM where you have sudo, use `--headless`.
The `--portable` flag installs Nix and the [shared CLI tools](nix/tools.nix) without cloning the repository or activating a Home Manager profile.

```bash
set -eo pipefail
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh |
    bash -s -- --portable
```

For reproducible installs, export `HM_BRANCH` with the full reviewed commit SHA and replace `master` in the URL with `$HM_BRANCH`.
This pins both the script and the flake. Even when run from a checkout, `./install.sh --portable` fetches the published flake and ignores the current project's flake.
Use `--dry-run` to print the plan without downloading anything.

Installation requires x86_64 Linux, Bash, curl, unzip, sha256sum, Bubblewrap, permission to create user and mount namespaces, GitHub downloads and `cache.nixos.org`.
The installer verifies the pinned Nix Portable download and builds the shared tools in a private store.
Bubblewrap gives the build an empty home and no access to the checkout.
The nested Nix sandbox is disabled for this build process. Use a trusted revision.

The installer uses `~/.local/share/home-manager/portable` or `$XDG_DATA_HOME/home-manager/portable` when set.
If the runtime makes your home read-only after setup, export `HM_PORTABLE_ROOT` with an absolute path in persistent, writable storage before installation.
Codex Cloud does this in its command sandbox, where only `/workspace` and `/tmp` are writable. Use `export HM_PORTABLE_ROOT=/workspace/.setup/portable` there.
Set the same value each time that you rerun the installer.
The setup step needs write access to `~/.local/bin`.

### Use the tools

The installer links the commands into `~/.local/bin`. If your environment omits that directory from `PATH`, add `export PATH="$HOME/.local/bin:$PATH"` to the runtime environment.

```bash
fd --version
rg --version
jq --version
nix --version
nix eval --offline --expr '6 * 7'
```

The shared tools use their own loader and libraries from the private store. They need no mount namespace or Nix process at runtime.
Keep the store with the environment snapshot. Bazelisk and Aspect can still need network access to download project tools.

The `nix` wrapper runs the verified CLI with `nix-command` and `flakes` enabled.
It uses the installation's `store` and `runtime-cache` directories, even if the agent's home is read-only.
You can evaluate local flakes and inspect store paths in the standard agent sandbox.

### Use project dev shells

The `nix` wrapper uses Bubblewrap to mount the private store at `/nix` for each command. Dev shells and builds need this mount.
It turns off the Nix build sandbox, because Codex Cloud refuses a system call that the sandbox needs.

The Codex command sandbox blocks the mount. `nix` then prints a message, and dev shells and builds fail.
Codex must run these commands outside its sandbox. Add this to the `AGENTS.md` of each project:

```markdown
In Codex Cloud, run `nix develop -c <command>` outside the sandbox. Request escalated permissions for it.
```

Load each dev shell during the setup of the environment, so that the published environment contains it:

```bash
nix develop -c true
```

If you restrict internet access, allow `raw.githubusercontent.com`, `api.github.com` and `cache.nixos.org` in addition to the package manager preset.
Your projects can need more domains.

The installer deletes its build dependencies and the bundle that it replaces. It keeps every other store path, such as loaded dev shells.
Rerun the install script to update the links. A conflicting command in `~/.local/bin` stops the install before it switches the active package.
The installer links the shared `~/.ripgreprc` and `~/.tmux.conf` only if those paths are free. It keeps existing files and symlinks.
This mode leaves the shell startup files, Git, SSH, credentials and agent CLIs under runtime control.

## Supply-chain checks

The scanner catalogs Nix packages in the x86_64 WSL2 generation.
The pull request workflow compares vulnerability findings when `flake.nix`, `flake.lock`, or a file under `nix/` changes.
The daily scan reports current findings on the default branch and fails for high or critical findings.
The scan lists findings that a Nixpkgs patch names by CVE in a separate table, and they do not fail it.
Read scan results in the workflow summary.
Merge dependency updates manually.

## Agent settings

Claude Code and Codex share one [instruction file](nix/files/agents/AGENTS.md).
Home Manager links `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md` to that file in the clone.

Desktop profiles link both settings files directly to their writable checkout files.
Local edits and CLI migrations appear in the Git diff.

| Agent file                | Checkout file                                          |
| ------------------------- | ------------------------------------------------------ |
| `~/.claude/settings.json` | [Claude Code settings](nix/files/claude/settings.json) |
| `~/.codex/config.toml`    | [Codex config](nix/files/codex/config.toml)            |

On headless hosts, Home Manager generates a read-only Codex config with the 1Password plugin disabled.
Edit the checkout template and run `nix run .#switch` to update it.
Claude settings keep their writable link.

If a regular file replaces a settings link, the next switch moves it to a `.pre-hm` backup with a timestamp.
Copy the edits that you want to keep into the checkout file.

If `~/.codex/rules` is missing, [activation](nix/modules/agents.nix) clones the Codex rules repository there.
The Codex shell environment policy excludes inherited `AWS_*` and `AZURE_*` variables.
Login credentials stay in `~/.claude` and `~/.codex` and never enter the repository.

Keep credentials out of tracked settings and Nix files.
The Nix store gives read access to all local users.
