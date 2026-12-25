# Credential storage and security review

Native desktops and both WSL2 variants allow the encrypted 1Password vault, OS keyrings, Git metadata and SSH public keys.
Keep plaintext tokens and private keys out of files, Nix expressions, shell startup scripts and agent settings.
This review covers the tracked configuration on master at `f67941d`.
A search found no obvious private key blocks or common token prefixes.
It did not cover Git history, live accounts, machines or backups.

## Findings and controls

| Risk   | Finding                                                                                                                             | Action                                                                                                                                                                                      |
| ------ | ----------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| High   | Codex requested file storage and allowed MCP OAuth to fall back to files.                                                           | Native desktops and WSL2 require the OS keyring for both. Run `nix run .#unlock` on WSL2 if needed. Native headless profiles use file storage for both.                                     |
| High   | Claude Code on Linux and WSL can save login tokens in `~/.claude/.credentials.json`. GitHub CLI can fall back to `hosts.yml`.       | Use 1Password runtime credentials on these desktops. Avoid interactive credential persistence. Check for existing files below.                                                              |
| High   | Both agents link writable settings to the checkout. Nix copies tracked files to the readable store, including unstaged edits.       | Review changes **before** running Nix. Keep only references in configuration. Rotate exposed credentials even after removing a file.                                                        |
| High   | An agent, hook or extension with your account permissions can run authenticated commands or read process environments.              | Scope tokens to required repositories. Review app approvals. Avoid untrusted extensions. Codex filters inherited 1Password and GitHub variables. This does not isolate a same-user process. |
| Medium | Claude had Langfuse tracing and image capture enabled. Codex enabled tracing and prompt logging with no active OTEL trace exporter. | Tracing plugins, prompt logging and image capture now default off. Other analytics and local transcripts remain. Never paste secrets into prompts or tool arguments.                        |
| Medium | The installer downloads mutable scripts. Plugins, private rules and Windows tools on PATH cross additional trust boundaries.        | Review a pinned checkout, verify the paths of Windows executables and review plugin updates and rules. The WSL package scan excludes the native desktop app and does not scan secrets.      |

## Managed GitHub access

The managed GitHub launcher uses one short-lived process environment for each command.
It does not shorten the lifetime of the underlying token.
It overrides inherited GitHub tokens and clears 1Password session and service account variables before handing the token to GitHub CLI.
Provisioning never reads the token field.
Protect the references and ensure that fields labeled name and email contain only public metadata.

Credentials remain accessible to the GitHub CLI process, its children and potentially other same-user processes.
The launcher is not a sandbox.
An extension, alias or command can still print, transmit or save the token.
Review agents and extensions with the same care as scripts running under your own account.
With the example configuration disabled, GitHub CLI keeps its original authentication behavior.

## Short-lived VM exception

Only native headless profiles permit plaintext login files.
The default Codex, Claude Code and GitHub CLI directories are owner-only.
This does not protect against privileged processes, same-user agents, mounted volumes, backups or snapshots.
Use short-lived credentials and the minimum permissions that the job needs.
Never put credentials in the checkout, the Nix store or a VM image.

Before retaining a disk, log out of clients, revoke unused tokens and inspect remaining credential files and backups.
Destroy disposable disks and snapshots with the VM.
Moving to a desktop profile does not migrate or erase existing credentials.

## WSL2 keyring

The [unlock app](nix/apps.nix) reads a dedicated keyring password through Windows 1Password and passes it through standard input.
GNOME Keyring stores its encrypted login collection in the WSL user profile.
Unlocking does not expose the Windows vault as a Linux keyring.
The Linux collection can remain unlocked after Windows 1Password locks.
End the WSL session with `wsl.exe --terminate <distribution>` from Windows when that access should end.
This stops all processes in that distribution.

## Desktop migration

1. Check for old `~/.codex/auth.json`, `~/.codex/.credentials.json`, `~/.claude/.credentials.json`, `~/.config/gh/hosts.yml` and `~/.git-credentials`.
   Inspect SSH key locations, shell history, agent logs and `.pre-hm` backups locally.
   Avoid printing values into logs.
   Activation warns about common file paths and leaves existing credentials alone.
2. Revoke or rotate old tokens and replace any exported private keys.
   Use the original client to sign out and remove obsolete copies after verifying recovery access.
   Changing the profile cannot erase old files or backups.
3. Enable desktop integration before using `op`.
   Use the macOS Keychain where available.
   On Linux and WSL, use a 1Password reference for a Claude Code setup token instead of `/login`.
   For example, replace the reference in `CLAUDE_CODE_OAUTH_TOKEN='op://Development/Claude/token' op run -- claude`.
   Use the Windows CLI through a Linux shell pipe or command substitution on WSL, since Windows `op run` starts Windows processes.
   Do not use shell tracing.
4. Sign in to Codex only with a working keyring.
   Stop if the client reports an unavailable keyring.
   Check again for new plaintext files after authentication or client updates.

Home Manager does not enforce a system-wide storage policy.
Other clients, explicit login commands, overrides, logs, crash dumps and native headless generations can persist credentials.
