# shellcheck shell=bash
# Network test for a published commit, which the portable workflow runs. Run from a host with user namespaces.
set -Eeuo pipefail
trap 'echo "${BASH_SOURCE[0]}:$LINENO failed" >&2' ERR

export HM_BRANCH=${1:?Pass a full commit SHA}
[[ $HM_BRANCH =~ ^[0-9a-f]{40}$ ]]
tests=$(cd "$(dirname "$0")" && pwd -P)
work=$(mktemp -d)
cleanup() {
  # Store directories are read-only. Leave symlinks and their targets alone.
  find "$work" -type d -exec chmod u+w {} +
  rm -rf -- "$work"
}
trap cleanup EXIT
export HOME="$work/home" HM_PORTABLE_ROOT="$work/tools" XDG_CACHE_HOME="$work/cache"
unset RIPGREP_CONFIG_PATH NIX_CONFIG NIX_PATH NIX_REMOTE NIX_STORE_DIR NIX_USER_CONF_FILES
mkdir -p "$HOME/.local/bin" "$work/project" "$work/bin" "$work/tmp"
export TMPDIR="$work/tmp"
echo keep >"$HOME/.tmux.conf"
cd "$work/project"
echo 'throw "unrelated checkout"' >flake.nix
for tool in git nix sudo; do
  printf '#!%s\ntouch "%s/forbidden"\nexit 1\n' "$(command -v bash)" "$HOME" >"$work/bin/$tool"
done
chmod +x "$work/bin/"*
export PATH="$HOME/.local/bin:$work/bin:$PATH"

installFromCurl() {
  curl -fsSL "https://raw.githubusercontent.com/scalar0/home-manager/$HM_BRANCH/install.sh" |
    bash -s -- --portable
}

installFromCurl
bundle=$(readlink "$HM_PORTABLE_ROOT/current")
# The store holds only the bundle and its check, without the build dependencies.
diff <(nix path-info --all | sort) <(nix path-info --recursive /nix/portable /nix/portable-1 | sort)
installFromCurl
[[ $bundle == "$(readlink "$HM_PORTABLE_ROOT/current")" ]]
[[ ! -e $HOME/forbidden && ! -e $HOME/.config/home-manager && ! -e .git ]]
[[ $(cat "$HOME/.tmux.conf") == keep && -L $HOME/.ripgreprc ]]
[[ $(fd --type f '^flake[.]nix$') == flake.nix ]]
[[ -e $HM_PORTABLE_ROOT/store$(nix eval --raw --expr 'builtins.toFile "default-root" ""') ]]
(
  unset HM_PORTABLE_ROOT
  bash "$tests/portable.sh"
  [[ -e $work/tools/store$(nix eval --raw --expr 'builtins.toFile "unset-root" ""') && ! -e $HOME/forbidden ]]
)

# Enter a dev shell under the Codex Cloud restriction: a seccomp filter that refuses setdomainname.
mkdir "$work/shell"
cat >"$work/shell/flake.nix" <<FLAKE
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/$(jq -er .nodes.nixpkgs.locked.rev "$tests/../../flake.lock")";
  outputs = { nixpkgs, ... }: let pkgs = nixpkgs.legacyPackages.x86_64-linux; in {
    devShells.x86_64-linux.default = pkgs.mkShellNoCC { packages = [ pkgs.hello ]; };
  };
}
FLAKE
# Load the syscall number, compare it with 171, then return EPERM or allow.
python3 -I -c 'import struct, sys
for op in (0x20, 0, 0, 0), (0x15, 0, 1, 171), (6, 0, 0, 0x50001), (6, 0, 0, 0x7FFF0000):
    sys.stdout.buffer.write(struct.pack("<HBBI", *op))' >"$work/seccomp"
[[ $(bwrap --dev-bind / / --seccomp 9 nix develop "path:$work/shell" -c hello 9<"$work/seccomp") == 'Hello, world!' ]]
# Reinstallation keeps the dev shell.
installFromCurl
[[ $(nix develop --offline "path:$work/shell" -c hello) == 'Hello, world!' ]]

# Reject an unrelated command before creating any new links.
mv "$HOME/.local/bin/nix" "$work/saved"
mv "$HOME/.local/bin/fd" "$work/missing"
echo mine >"$HOME/.local/bin/nix"
if installFromCurl >"$work/conflict.log" 2>&1; then exit 1; fi
grep -F 'Existing command at' "$work/conflict.log" || {
  tail -30 "$work/conflict.log" >&2
  exit 1
}
[[ $(cat "$HOME/.local/bin/nix") == mine && ! -L $HOME/.local/bin/fd ]]
