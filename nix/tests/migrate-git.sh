# shellcheck shell=bash
set -euo pipefail

script=$1
HOME=$(mktemp -d)
export HOME
cd "$HOME"
run() { if [[ ! -v DRY_RUN ]]; then "$@"; fi; }
errorEcho() { echo "$*" >&2; }
# shellcheck source=/dev/null
migrate() { source "$script" "$1"; }
mkdir .config windows
echo private >windows/config
ln -s "$HOME/windows" .config/git

# Native hosts and unknown targets must never follow or replace a directory link.
if migrate ""; then exit 1; fi
if migrate "$HOME/other"; then exit 1; fi
DRY_RUN=1 migrate "$HOME/windows"
[[ -L .config/git && ! -L .config/git.pre-hm ]]
ln -s missing .config/git.pre-hm
if migrate "$HOME/windows"; then exit 1; fi
[[ -L .config/git && $(readlink .config/git.pre-hm) == missing ]]
unlink .config/git.pre-hm

migrate "$HOME/windows"
[[ ! -L .config/git && $(readlink .config/git.pre-hm) == "$HOME/windows" ]]
mkdir .config/git
echo local >.config/git/config
migrate "$HOME/windows"
[[ $(cat windows/config) == private && $(cat .config/git/config) == local ]]
