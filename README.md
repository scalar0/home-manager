---
title: Home Manager for Linux, macOS and WSL2
---

# Home Manager for Linux, macOS and WSL2

[install.sh](install.sh) installs Nix if needed and applies the locked Home Manager configuration for your account.
The profiles share Bash, command-line tools, Git settings, Claude Code and Codex.
Each project supplies its development tools through its flake.
For Codex Cloud, Claude Cloud and other managed VMs, see [Portable tools](#portable-tools).

## Install once

Review [install.sh](install.sh), then run one of these commands as your regular user.

### Desktop with 1Password

```bash
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh | bash -s -- --desktop
```

### Headless

```bash
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh | bash -s -- --headless
```

### Setup steps

If you already have the checkout, run `./install.sh --desktop` or `./install.sh --headless` from its root.
Running `./install.sh` alone still selects desktop. These flags select the Home Manager profile and leave network tags unchanged.
Start with curl and the standard system tools, including Bash and tar.
You do not need Git, Nix or a checkout.
Use systemd on Linux.
On WSL2, enable systemd in `/etc/wsl.conf` and restart the instance first.

1. If Nix is missing, the script runs the [official installer](https://nixos.org/nix/install) with `--daemon --yes`.
   This requires sudo.
   On Linux, the script installs missing xz tools through APT or DNF.
   Other Linux distributions must supply xz.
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

### Headless hosts

The `--headless` flag keeps the 1Password CLI (`op`) for terminal sign-in and service accounts.
Use standard OpenSSH with local keys or a forwarded agent.
Git signing is opt-in.
The profile omits the desktop signer, the 1Password SSH socket, the Windows MCP launcher and VS Code Git settings.
It disables the desktop-only 1Password plugin in Codex.

Headless WSL2 keeps its temporary directory, cleanup timer and SSH server settings.
It uses local Git files and Linux SSH.
It does not need a Windows home directory, Windows OpenSSH or 1Password for Windows.

## Select a profile

The script detects the OS, CPU and WSL2 kernel.
Use `--target` to select a profile explicitly, for example `./install.sh --target aarch64-apple-darwin`.
The profile must match the host architecture and operating system.
WSL2 uses the Linux Nix system with extra modules.

| Host          | Home Manager profile | Accepted triplet alias       |
| ------------- | -------------------- | ---------------------------- |
| Linux x86_64  | `x86_64-linux`       | `x86_64-unknown-linux`       |
| Linux ARM64   | `aarch64-linux`      | `aarch64-unknown-linux`      |
| Apple Silicon | `aarch64-darwin`     | `aarch64-apple-darwin`       |
| WSL2 x86_64   | `x86_64-linux-wsl2`  | `x86_64-unknown-linux-wsl2`  |
| WSL2 ARM64    | `aarch64-linux-wsl2` | `aarch64-unknown-linux-wsl2` |

The desktop profiles use the names above, including when you pass `--desktop`.
Each profile also has a `-headless` variant, such as `x86_64-linux-wsl2-headless`.
The installer adds this suffix when you pass `--headless`.
For a custom WSL2 kernel without a WSL2 marker, select the WSL2 profile explicitly.
Intel Macs and WSL1 are unsupported.

## Manage the environment

Run these commands from the checkout, normally `~/.config/home-manager`.
The Nix apps read the saved profile and work independently of the installer.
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
| `nix fmt`                                  | Format the source files.                                 |
| `nix flake check`                          | Build and test the profiles for the local Nix system.    |
| `nix flake check --all-systems --no-build` | Evaluate all profiles.                                   |

To change profiles or migrate an existing installation without a saved profile, pass a full profile name to the switch app.
For example, on x86_64 Linux run `nix run .#switch -- --profile x86_64-linux-headless`.
The next switch and upgrade reuse that choice.
If `~/.config/git` links into Windows, move the link aside before selecting a profile with local Git settings.
This prevents a switch from writing through the link.

## Temporary files on WSL2

`TMPDIR` is `~/.local/state/wsl-rootfs/tmp`, which is on disk.
A daily timer deletes files there that nothing read or changed for 7 days.
Keep work that you need in another directory.
Native Linux and macOS keep their usual temporary directories.

## Git config

On native and headless hosts, Home Manager installs the [shared config](nix/files/git/config) and [commit template](nix/files/git/.gitcommit) in `~/.config/git`.
Git reads your existing `~/.gitconfig` last.
The desktop config enables SSH commit signing and uses `code --wait` as the editor.
Set your identity and any signing key in the private `~/.config/git/identities.gitconfig` file.
Override the editor in `~/.gitconfig` if needed.

### 1Password authentication and signing on desktop hosts

Install the 1Password desktop app on the host and [enable its SSH agent](https://developer.1password.com/docs/ssh/agent/).
For WSL2, install it on Windows.
The `op` CLI alone cannot provide the agent or signer.
Set `user.signingKey` to the **public** SSH key from 1Password in your private identity file.
Keep the private key in 1Password.

| Host  | Git SSH agent                                                      | Git signing program                                      |
| ----- | ------------------------------------------------------------------ | -------------------------------------------------------- |
| Linux | `~/.1password/agent.sock`                                          | `/opt/1Password/op-ssh-sign`                             |
| macOS | `~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock` | `/Applications/1Password.app/Contents/MacOS/op-ssh-sign` |
| WSL2  | Windows OpenSSH and the Windows 1Password agent                    | `op-ssh-sign-wsl.exe` on PATH                            |

On native hosts, Git uses OpenSSH's `IdentityAgent` option.
Other SSH clients keep their existing settings.
If your desktop app lives elsewhere, override `gpg.ssh.program` in your native `~/.gitconfig`.
Check the effective settings with `git config --show-origin --get core.sshCommand` and `git config --show-origin --get gpg.ssh.program`.

### Windows and desktop WSL2

Windows and WSL share one Git config.
Home Manager links `~/.config/git` to `/mnt/c/Users/me/.config/git`.
Each system adds its own overrides file, which Git reads last.

| File in [nix/files/git](nix/files/git) | Live file                                                                  | Installed by this repository          |
| -------------------------------------- | -------------------------------------------------------------------------- | ------------------------------------- |
| `config`                               | Windows `~/.config/git/config`, which WSL reads through the directory link | No. Copy changes to Windows yourself. |
| `.gitcommit`                           | Windows `~/.config/git/.gitcommit`                                         | No. Copy changes to Windows yourself. |
| `windows.gitconfig`                    | Windows `~/.gitconfig`                                                     | No. Copy changes to Windows yourself. |
| `wsl.gitconfig`                        | WSL `~/.gitconfig`                                                         | Yes, Home Manager links it.           |

The repository does not store `identities.gitconfig` or `gh.scalar0.gitconfig`.
They name private accounts and hold the emails and signing keys.
On desktop WSL2, they stay in the Windows `~/.config/git` directory.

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
Nix verifies each download and installs both CLIs in the Home Manager generation.
Switching to an earlier generation restores its CLI versions.
Credentials, plugins and writable settings remain in your home directory.

Use `nix run .#upgrade -- --agents` in place of the old `switch --upgrade` shortcut.
To review changes first, run `nix run .#update -- --agents` and inspect `git diff -- nix/agents.lock.json` before switching.
Commit the reviewed lock changes to share the same versions across machines.

After migrating from standalone installs, open a fresh Bash session and run `type -a codex claude`.
The commands in `~/.nix-profile/bin` should appear first.
Home Manager leaves older copies in `~/.local/bin` untouched.

Use `fd` to find files, `rg` for text, `ast-grep` for syntax-aware searches and `hyperfine` to benchmark commands.
The [ripgrep defaults](nix/files/ripgreprc) include hidden files, use smart case and skip `.git`, `node_modules` and `.venv`.
Ripgrep chooses its own I/O strategy, can search in parallel and preserves indentation.
Pass `--sort path` when you need stable output order.

Enter a project's development shell with `nix develop`.
For a one-off command, use `nix shell nixpkgs#<package>`.

## Portable tools

Use the same setup command on Codex Cloud and Claude Cloud when the host meets the requirements below.
The `--portable` flag installs Nix and 15 shared CLI tools without cloning the repository or activating a Home Manager profile.
Use it on its own or with `--dry-run`. The `--desktop`, `--headless` and `--target` options select Home Manager profiles.

```bash
set -eo pipefail
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh |
    bash -s -- --portable
```

For reproducible installs, export `HM_BRANCH` with the full reviewed commit SHA and replace `master` in the URL with `$HM_BRANCH`.
This pins both the script and the flake. Even when run from a checkout, `./install.sh --portable` fetches the published flake and ignores the current project's flake.
Use `--dry-run` to print the plan without downloading anything.

Installation requires x86_64 Linux, Bash, curl, unzip, sha256sum, Bubblewrap, permission to create user and mount namespaces, GitHub downloads and `cache.nixos.org`.
The installer verifies the pinned Nix Portable download and builds the [shared tools](nix/tools.nix) in a private store.
Bubblewrap gives the build an empty home and no access to the checkout.
The nested Nix sandbox is disabled for this build process. Use a trusted revision.

Fresh installs use `~/.local/share/home-manager/portable` or `$XDG_DATA_HOME/home-manager/portable` when set.
If the runtime makes your home read-only after setup, export `HM_PORTABLE_ROOT` with an absolute path in persistent, writable storage before installation.
For example, on a host with a private `/workspace`, use `export HM_PORTABLE_ROOT=/workspace/.setup/portable`.
The setup step needs write access to `~/.local/bin`.

**Upgrading an existing installation.** Replace `--target codex-cloud` with `--portable` in your setup script.
The installer reuses the previous store when the managed `nix` and `fd` links still point to it.
If the links are missing, set `HM_PORTABLE_ROOT` to the previous install directory. The old `HM_CLOUD_ROOT` variable also works when `HM_PORTABLE_ROOT` is unset.

### Use the tools

The installer links the commands into `~/.local/bin`. If your environment omits that directory from `PATH`, add `export PATH="$HOME/.local/bin:$PATH"` to the runtime environment.
You can also use the `run` launcher in the installation directory, for example `~/.local/share/home-manager/portable/run fd --version` with the default location.

```bash
fd --version
rg --version
jq --version
nix --version
nix config show store
nix eval --offline --expr '6 * 7'
```

The 15 shared tools use their own loader and libraries from the private store. They need no mount namespace or Nix process at runtime.
Keep the store with the environment snapshot. Bazelisk and Aspect can still need network access to download project tools.

The `nix` wrapper runs the verified CLI with `nix-command` and `flakes` enabled.
It uses the installation's `store` and `runtime-cache` directories, even if the agent's home is read-only.
You can evaluate local flakes and inspect store paths in the standard agent sandbox.
Builds and commands that mount the store at `/nix` can still require namespace permissions.

Rerun the install script to update the links. A conflicting command in `~/.local/bin` stops the install before it switches the active package.
The installer links the shared `~/.ripgreprc` and `~/.tmux.conf` only if those paths are free. It keeps existing files and symlinks.
This target skips Home Manager activation and leaves the shell startup files, Git, SSH, credentials and agent CLIs under runtime control.

### Verify the installer

From this checkout, run `bash nix/tests/install-portable.sh COMMIT_SHA` with a full commit SHA available on GitHub.
This network test uses an empty home, cache and store. It checks installation, reinstallation and conflicts.
After installing on the VM, run `bash nix/tests/portable.sh` from a fresh agent command with the normal sandbox and inherited `PATH`.
This checks all 16 commands, including offline flake evaluation, a local Bazelisk dispatch and the Aspect launcher version. It expects the shared ripgrep settings.

## SSH server on Ubuntu WSL2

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
The default Codex permission profile denies sandboxed reads of the local and mounted Windows AWS and Azure directories.
If the Windows profile path differs, update the two Windows deny rules in [the Codex config](nix/files/codex/config.toml).
The Codex shell environment policy excludes inherited `AWS_*` and `AZURE_*` variables.
Login credentials stay in `~/.claude` and `~/.codex` and never enter the repository.

Keep credentials out of tracked settings and Nix files.
The Nix store gives read access to all local users.
