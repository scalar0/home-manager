---
title: Home Manager for Linux, macOS and WSL2
---

# Home Manager for Linux, macOS and WSL2

[install.sh](install.sh) installs Nix if needed and applies the locked Home Manager configuration for your account.
The profiles share Bash, command-line tools, Git settings, Claude Code and Codex.
Each project supplies its development tools through its flake.

## Install once

Review [install.sh](install.sh), then run one of these commands as your regular user.

### Desktop with 1Password

```bash
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh | bash
```

### Terminal only

```bash
curl -fsSL https://raw.githubusercontent.com/scalar0/home-manager/master/install.sh | bash -s -- --headless
```

### Setup steps

If you already have the checkout, run `./install.sh` or `./install.sh --headless` from its root.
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
Review [credential storage](SECURITY.md) before signing in, especially after migrating from a headless profile.
Set up your private [Git identity](#git-config) before committing.

### Short-lived headless VMs

On native hosts, `--headless` keeps the standalone 1Password CLI and standard OpenSSH.
Use local keys or a forwarded agent.
Git signing is opt-in.
Codex disables its 1Password plugin and stores both login and MCP OAuth credentials in local files.
No keyring or desktop session is required.

1. For an existing x86_64 Linux VM, run `nix run .#switch -- --profile x86_64-linux-headless`.
   Use `aarch64-linux-headless` on ARM.
2. Run `codex login --device-auth` and complete sign-in in a browser on another machine.
   Use `codex login status` to check the session.
3. Sign in to Claude Code if needed.
   With managed identities disabled, use `gh auth login --web --insecure-storage` only on a disposable VM.
   With managed identities enabled, use the [1Password launcher](#use-github-cli-with-1password).

Home Manager sets `~/.codex`, `~/.claude` and `~/.config/gh` to mode `0700` on these hosts.
Credentials can persist in plaintext until you remove them or destroy the disk.
Keep VM disks, home directories and snapshots out of reusable images and backups.
See [cleanup and migration](SECURITY.md) before reusing a machine.

### WSL2 with 1Password for Windows

Both WSL2 variants use Windows 1Password, Windows OpenSSH, SSH signing and the Windows MCP link.
The `-wsl2-headless` profile omits VS Code settings and keeps the desktop credential policy.
After migrating from an older terminal-only WSL profile, review existing plaintext files and Git includes.

Windows 1Password does not provide the Linux Secret Service that Codex needs.
If you already have an unlocked Linux keyring, keep using it.
Otherwise, after setting up [Windows integration](#1password-authentication-and-signing-on-desktop-hosts), use the following steps.

1. Create a dedicated password in 1Password at `op://Private/WSL Keyring/password`.
   For an existing GNOME login keyring, use its current password.
   Never use your 1Password account password.
2. In the WSL checkout, run `nix run .#unlock`.
   To use another reference, run `nix run .#unlock -- 'op://My Vault/WSL Keyring/password'`.
   The command starts GNOME Keyring with only the secrets component and verifies that the default collection is unlocked.
3. Sign in to Codex once.
   Run `nix run .#unlock` again after WSL restarts or the keyring locks.

The unlock command needs a systemd user session with D-Bus and `op.exe` on PATH.
If unlocking fails, check `busctl --user list`, `op.exe whoami` and the saved password.
Changing the password field alone does not rotate the keyring password.
No switch or installation step reads the password.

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

Each profile also has a `-headless` variant, such as `x86_64-linux-wsl2-headless`.
The installer adds this suffix when you pass `--headless`.
For a custom WSL2 kernel without a WSL2 marker, select the WSL2 profile explicitly.
Intel Macs and WSL1 are unsupported.

## Manage the environment

Run these commands from the checkout, normally `~/.config/home-manager`.
The Nix apps read the saved profile and work independently of the installer.
Nix reads files tracked by Git, so run `git add` on new files before a switch.

| Command                                    | Action                                                      |
| ------------------------------------------ | ----------------------------------------------------------- |
| `nix run .#switch`                         | Apply the locked configuration for the saved profile.       |
| `nix run .#switch -- --dry-run`            | Preview activation without changing the saved profile.      |
| `nix run .#unlock`                         | Unlock the Linux keyring on WSL2 using Windows 1Password.   |
| `nix run .#provision -- --dry-run`         | Preview managed identity paths without accessing 1Password. |
| `nix run .#provision`                      | Refresh Git metadata and SSH public keys.                   |
| `nix run .#update`                         | Refresh both agent releases and the flake inputs.           |
| `nix run .#update -- --agents`             | Refresh both agents and leave `flake.lock` unchanged.       |
| `nix flake update`                         | Refresh only the flake inputs.                              |
| `nix run .#upgrade`                        | Refresh both locks and apply the saved profile.             |
| `nix run .#upgrade -- --agents`            | Refresh only the agent pins and apply the saved profile.    |
| `nix fmt`                                  | Format the source files.                                    |
| `nix flake check`                          | Build and test the profiles for the local Nix system.       |
| `nix flake check --all-systems --no-build` | Evaluate all profiles.                                      |

To change profiles or migrate an existing installation without a saved profile, pass a full profile name to the switch app.
For example, on x86_64 Linux run `nix run .#switch -- --profile x86_64-linux-headless`.
The next switch and upgrade reuse that choice.

## Temporary files on WSL2

`TMPDIR` is `~/.local/state/wsl-rootfs/tmp`, which is on disk.
A daily timer deletes files there that nothing read or changed for 7 days.
Keep work that you need in another directory.
Native Linux and macOS keep their usual temporary directories.

## Git config

Home Manager installs the [portable settings](nix/files/git/config), [profile settings](nix/modules/git.nix) and [commit template](nix/files/git/.gitcommit) in `~/.config/git` on every host.
Git reads your existing `~/.gitconfig` last.
Native desktops and both WSL2 variants enable SSH commit signing.
Profiles without `--headless` use `code --wait` as the editor.
If you keep manual identities, set your identity and any signing key in `~/.config/git/identities.gitconfig` on native hosts.
WSL2 reads the private Windows identity file described below until you enable provisioning.
Override the editor in `~/.gitconfig` if needed.

### 1Password authentication and signing on desktop hosts

Home Manager installs the desktop app, `op` and `1password-mcp` on native Linux and Apple Silicon.
On macOS, open `1Password.app` from `~/Applications/Home Manager Apps`.
Grant App Management permission if macOS asks during activation.
On Linux, open `1password` and check desktop integration with `op whoami`.
Home Manager prefers an installed setgid CLI in `/run/wrappers/bin`, `/usr/bin` or `/usr/local/bin`.
If the app cannot authenticate the Nix CLI, install the official system CLI or enable the NixOS modules `programs._1password` and `programs._1password-gui`.
Home Manager cannot grant system privileges.

On WSL2, install the app and CLI on Windows.
Expose `op.exe`, `op-ssh-sign-wsl.exe` and `1password-mcp.exe` on the Windows PATH.
The switch app links the mounted MCP executable at `~/.local/bin/1password-mcp`.
If it is missing, fix PATH and switch again.
Windows interop alone does not guarantee support for every MCP feature.

Unlock the app and enable [the SSH agent](https://developer.1password.com/docs/ssh/agent/), CLI integration and MCP access.
The `op` CLI alone cannot provide the agent or signer.
Set `user.signingKey` to the **public** SSH key from 1Password in your private identity file.
Keep the private key in 1Password.

| Host  | Git SSH agent                                                      | Git signing program                              |
| ----- | ------------------------------------------------------------------ | ------------------------------------------------ |
| Linux | `~/.1password/agent.sock`                                          | Nixpkgs `op-ssh-sign`                            |
| macOS | `~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock` | `op-ssh-sign` inside the Home Manager app bundle |
| WSL2  | Windows OpenSSH and the Windows 1Password agent                    | `op-ssh-sign-wsl.exe` on PATH                    |

On native hosts, Git uses OpenSSH's `IdentityAgent` option.
Other SSH clients keep their existing settings.
If your desktop app lives elsewhere, override `gpg.ssh.program` in your native `~/.gitconfig`.
Check the effective settings with `git config --show-origin --get core.sshCommand` and `git config --show-origin --get gpg.ssh.program`.

### Provision identities from 1Password

The example [identity configuration](nix/identities.nix) is disabled.
You can keep your current Git identity files unchanged.
For managed identities, follow these steps.

1. Replace the examples with your own references in the VCS vault.
   The Git item must have public `name` and `email` fields.
   Use only SSH `public key` fields for authentication and signing.
   The two keys can be the same.
   Never put a field value in Nix.
   Vault names, item names and organization names will be visible in the checkout and store.
2. Set `enable = true` and run `nix run .#switch`.
   No activation step queries 1Password.
   On native headless hosts, sign in with `eval "$(op signin)"` and supply the matching key through your SSH agent.
3. Run `nix run .#provision -- --dry-run`.
   If an SSH config already exists, put `Include hm-vcs.conf` before its first directive.
   Otherwise provisioning creates the include.
4. Run `nix run .#provision` and approve 1Password access.
   Repeat this command after changing public fields or rotating keys.
   Review `git config --show-origin --get user.email` and `git remote get-url origin` inside a repository.

Git reads local `~/.config/git/hm-<identity>.gitconfig` files and uses the default account unless a remote matches another account.
The example matches `git@github-work:owner/repo` and canonical SSH or HTTPS URLs under `example-org/`.
Git rewrites canonical SSH URLs for those organizations to select the matching SSH key, including during clone.
HTTPS retains its original transport.
Use the exact configured capitalization for organization names.
Check repositories with multiple remotes or local overrides before committing.

Provisioning writes `~/.ssh/hm-vcs.conf` and public `hm-*.pub` files with restricted permissions.
WSL2 uses `op.exe` and the Windows user profile for SSH files.
Git metadata stays in Linux.
Windows ACLs govern files on mounted drives.
Provisioning refuses unmanaged destinations and stages replacements only after validating all fields.
Disabling it and switching restores manual Git includes.
Remove the SSH include and obsolete generated files yourself after checking the paths.

### Use GitHub CLI with 1Password

With managed identities enabled, store each GitHub token in the referenced `token` field.
Use fine-grained tokens with only the required repository permissions.
Run `nix run .#switch` after changing references.
Rotating a token in the vault takes effect on the next authenticated invocation.

Run `gh api user --jq .login` to check the default account.
Run `GH_IDENTITY=work gh api user --jq .login` to check the work account.
Git chooses commit identities by remote URL.
GitHub CLI uses `GH_IDENTITY` or the configured default, including when an agent calls it.

The launcher reads one field with `op read` or Windows `op.exe read` and passes `GH_TOKEN` to the GitHub CLI process.
A failed read or unknown account stops the command.
The launcher accepts plain `gh auth status` and blocks other direct `gh auth` commands.
Use 1Password to change credentials.
Version, help and completion commands skip vault access.
Review [the security limits](SECURITY.md) before running extensions or agent commands.

### Windows and WSL2

WSL2 owns its Linux Git configuration.
By default, WSL2 includes `/mnt/c/Users/me/.config/git/identities.gitconfig` to reuse your Windows identity and signing key.
If your Windows account uses another path, adjust `windowsGit` in the [Git module](nix/modules/git.nix).
Use relative paths such as `gh.scalar0.gitconfig` for sibling files included by the Windows identity file.
Git resolves `~` against the Linux home when running under WSL2.
Keep all identity files private.

On the first WSL2 switch, Home Manager moves the old `~/.config/git` directory link to `~/.config/git.pre-hm`.
It checks the expected target and stops on an unexpected link or existing backup.
It leaves the Windows files untouched.
Move conflicting links or backups aside before retrying.
Use `nix run .#switch -- --dry-run` to preview the migration.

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

On native headless hosts, Home Manager generates a read-only Codex config with the 1Password plugin disabled.
Edit the checkout template and run `nix run .#switch` to update it.
Claude settings keep their writable link.
Switching back to a desktop profile restores the writable Codex link.

If a regular file replaces a settings link, the next switch moves it to a `.pre-hm` backup with a timestamp.
Copy the edits that you want to keep into the checkout file.

If `~/.codex/rules` is missing, [activation](nix/modules/agents.nix) clones the Codex rules repository there.
The default Codex permission profile denies sandboxed reads of the local and mounted Windows AWS and Azure directories.
If the Windows profile path differs, update the two Windows deny rules in [the Codex config](nix/files/codex/config.toml).
The Codex shell environment policy excludes inherited `AWS_*` and `AZURE_*` variables.
It also excludes `OP_*`, `GH_TOKEN` and `GITHUB_TOKEN`.

Keep credentials out of tracked settings and Nix files.
The Nix store gives read access to all local users.
