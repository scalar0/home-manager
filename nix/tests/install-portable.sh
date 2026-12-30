# shellcheck shell=bash
# Opt-in network test for a published commit. Run from a host with user namespaces.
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
unset HM_CLOUD_ROOT RIPGREP_CONFIG_PATH NIX_CONFIG NIX_PATH NIX_REMOTE NIX_STORE_DIR NIX_USER_CONF_FILES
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
# A fresh process can recover a custom setup directory from existing links.
(
  unset HM_PORTABLE_ROOT
  installFromCurl
)
[[ $bundle == "$(readlink "$HM_PORTABLE_ROOT/current")" ]]
[[ ! -e $HOME/forbidden && ! -e $HOME/.config/home-manager && ! -e .git ]]
[[ $(cat "$HOME/.tmux.conf") == keep && -L $HOME/.ripgreprc ]]
[[ $("$HM_PORTABLE_ROOT/run" fd --type f '^flake[.]nix$') == flake.nix ]]
[[ $("$HM_PORTABLE_ROOT/run" nix config show store) == "$HM_PORTABLE_ROOT/store" ]]
(
  unset HM_PORTABLE_ROOT
  bash "$tests/portable.sh"
  [[ $(nix config show store) == "$work/tools/store" && ! -e $HOME/forbidden ]]
)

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
