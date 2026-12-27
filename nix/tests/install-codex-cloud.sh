# shellcheck shell=bash
# Opt-in network test for a published commit. Run from a host with user namespaces.
set -euo pipefail

export HM_BRANCH=${1:?Pass a full commit SHA}
[[ $HM_BRANCH =~ ^[0-9a-f]{40}$ ]]
work=$(mktemp -d)
cleanup() {
  # Store directories are read-only. Leave symlinks and their targets alone.
  find "$work" -type d -exec chmod u+w {} +
  rm -rf -- "$work"
}
trap cleanup EXIT
export HOME="$work/home" HM_CLOUD_ROOT="$work/tools" XDG_CACHE_HOME="$work/cache"
unset NIX_CONFIG NIX_PATH NIX_REMOTE NIX_STORE_DIR NIX_USER_CONF_FILES
mkdir "$HOME" "$work/project" "$work/bin"
cd "$work/project"
echo 'throw "unrelated checkout"' >flake.nix
for tool in git nix sudo; do
  printf '#!%s\ntouch "%s/forbidden"\nexit 1\n' "$(command -v bash)" "$HOME" >"$work/bin/$tool"
done
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH"

installFromCurl() {
  curl -fsSL "https://raw.githubusercontent.com/scalar0/home-manager/$HM_BRANCH/install.sh" |
    bash -s -- --target codex-cloud
}

installFromCurl
bundle=$(readlink "$HM_CLOUD_ROOT/store/nix/cloud")
installFromCurl
[[ $bundle == "$(readlink "$HM_CLOUD_ROOT/store/nix/cloud")" ]]
[[ ! -e $HOME/forbidden && ! -e $HOME/.config/home-manager && ! -e .git ]]
"$HM_CLOUD_ROOT/run" bash -es -- "$bundle" <<'CHECK'
test "$(command -v fd)" = "$1/bin/fd"
test -f "$(fd --type f '^flake[.]nix$')"
CHECK
