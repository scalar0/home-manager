#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'HELP'
Usage: ./deploy.sh [switch | update | upgrade] [--target PROFILE] [--upgrade] [-- HOME_MANAGER_ARGS...]

  Without a checkout, clone scalar0/home-manager into ~/.config/home-manager.
  If Nix is missing, install it in daemon mode (requires sudo).

  switch    Apply the locked configuration (default).
  update    Update the flake inputs only.
  upgrade   Update inputs, switch, and upgrade Claude Code and Codex.
  --upgrade Upgrade Claude Code and Codex during a switch without updating inputs.
  --target  Select aarch64-darwin or either x86_64 or aarch64 with -linux
            or -linux-wsl2. Triplets such as aarch64-apple-darwin
            and x86_64-unknown-linux also work.
HELP
}

fail() {
  printf 'deploy: %s\n' "$*" >&2
  exit 2
}

action=switch
case ${1-} in
switch | update | upgrade)
  action=$1
  shift
  ;;
esac
target=
export HM_UPGRADE=0
while (($#)); do
  case $1 in
  --help | -h)
    usage
    exit 0
    ;;
  --target)
    [[ -n ${2-} ]] || fail "Missing profile after --target."
    target=$2
    shift 2
    ;;
  --upgrade)
    export HM_UPGRADE=1
    shift
    ;;
  --dry-run | -n)
    break
    ;;
  --)
    shift
    break
    ;;
  *) fail "Unknown argument '$1'. See --help." ;;
  esac
done

if [[ $action == update ]]; then
  [[ -z $target && $HM_UPGRADE == 0 && $# == 0 ]] || fail "update accepts no arguments."
fi

# Reject invalid targets before cloning or starting the privileged installer.
host="$(uname -s)-$(uname -m)"
case $host in
Linux-x86_64) system=x86_64-linux ;;
Linux-aarch64 | Linux-arm64) system=aarch64-linux ;;
Darwin-arm64 | Darwin-aarch64) system=aarch64-darwin ;;
*) fail "Unsupported host '$host'." ;;
esac

if [[ -z $target ]]; then
  target=$system
  if [[ $system == *-linux ]]; then
    case $(uname -r) in
    *[Ww][Ss][Ll]2* | *microsoft-standard*) target=$system-wsl2 ;;
    *[Mm]icrosoft*) fail "WSL1 is unsupported. Use WSL2 or select a profile explicitly." ;;
    esac
  fi
else
  target=${target/-apple-darwin/-darwin}
  target=${target/-unknown-linux-gnu/-linux}
  target=${target/-unknown-linux/-linux}
  case $target in
  "$system") ;;
  "$system"-wsl2) [[ $system == *-linux ]] || fail "WSL2 requires Linux." ;;
  *) fail "Profile '$target' is incompatible with '$system'." ;;
  esac
fi

# WSL2 links this directory into Windows. A native switch would write through it.
if [[ $target == *-linux && -L $HOME/.config/git && $(readlink "$HOME/.config/git") == /mnt/* ]]; then
  fail "Git settings point into Windows. Use the WSL2 profile or unlink the directory first."
fi

installNix() (
  command -v curl >/dev/null || fail "Install curl first."
  installer=$(mktemp)
  trap 'rm -f -- "$installer"' EXIT
  printf 'Installing Nix in daemon mode. The installer may ask for sudo.\n'
  curl --proto '=https' --tlsv1.2 -fsSL --output "$installer" https://nixos.org/nix/install
  sh "$installer" --daemon --yes
)

# A downloaded copy bootstraps the default checkout. A checkout can live anywhere.
checkout=$(cd -P -- "$(dirname -- "$0")" && pwd)
if [[ ! -f $checkout/flake.nix || ! -f $checkout/nix/home.nix ]]; then
  checkout=$HOME/.config/home-manager
  if [[ ! -e $checkout && ! -L $checkout ]]; then
    command -v git >/dev/null || fail "Install Git first."
    mkdir -p "$HOME/.config"
    git clone https://github.com/scalar0/home-manager.git "$checkout"
  fi
fi
[[ -f $checkout/flake.nix && -f $checkout/nix/home.nix && -f $checkout/deploy.sh ]] ||
  fail "Expected a current scalar0/home-manager checkout at $checkout. Check its contents before continuing."
cd -P -- "$checkout"
export HM_CHECKOUT=$PWD

# Reuse an installation even if the current shell predates its profile scripts.
export PATH="$PATH:$HOME/.nix-profile/bin:/nix/var/nix/profiles/default/bin"
if ! command -v nix >/dev/null; then
  installNix
  command -v nix >/dev/null || fail "Open a new shell and rerun deploy.sh to finish."
fi
export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
if [[ $action == update ]]; then
  exec nix flake update
fi
nixSystem=$(nix eval --impure --raw --expr builtins.currentSystem)
[[ $nixSystem == "$system" ]] ||
  fail "The installed Nix system does not match $system."

printf 'Deploying %s from %s\n' "$target" "$HM_CHECKOUT"
if [[ $action == upgrade ]]; then
  nix flake update
  export HM_UPGRADE=1
fi
exec nix run .#home-manager -- switch -b pre-hm --impure --flake ".#$target" "$@"
