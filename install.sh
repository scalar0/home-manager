#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'HELP'
Usage: ./install.sh [--headless] [--target PROFILE] [--dry-run]

  Install Nix if missing, prepare the checkout and activate the first generation.
  --headless   Use standard SSH without 1Password desktop integration. Keep the op CLI.
  --target     Select aarch64-darwin or either x86_64 or aarch64 with -linux
               or -linux-wsl2. Triplets such as aarch64-apple-darwin also work.
  --dry-run    Preview activation. Nix and checkout setup still run.

  After installation use nix run .#switch, nix run .#update or nix run .#upgrade.
HELP
}

fail() {
  printf 'install: %s\n' "$*" >&2
  exit 2
}

# The official Nix installer unpacks an xz archive on Linux.
ensureXz() {
  command -v xz >/dev/null && return 0
  if command -v apt-get >/dev/null; then
    sudo apt-get update
    sudo apt-get install -y --no-install-recommends xz-utils
  elif command -v dnf >/dev/null; then
    sudo dnf install -y xz
  else
    fail "The Nix installer requires xz. Install xz and rerun this command."
  fi
}

installNix() (
  command -v curl >/dev/null || fail "Install curl first."
  if [[ $system == *-linux ]]; then ensureXz; fi
  installer=$(mktemp)
  trap 'rm -f -- "$installer"' EXIT
  printf 'Installing Nix in daemon mode. The installer may ask for sudo.\n'
  curl --proto '=https' --tlsv1.2 -fsSL --output "$installer" https://nixos.org/nix/install
  sh "$installer" --daemon --yes
)

# Use the locked Git when the host lacks Git or has Apple's developer tools stub.
ensureGit() {
  local gitPath gitPackage
  gitPath=$(command -v git || true)
  if [[ -n $gitPath && ! ($system == *-darwin && $gitPath == /usr/bin/git) ]]; then
    return
  fi
  gitPackage=$(nix build --no-link --print-out-paths --inputs-from "$1" nixpkgs#git)
  export PATH="$gitPackage/bin:$PATH"
}

# A piped script must ignore the caller's working directory.
script=${BASH_SOURCE[0]-}
prepareCheckout() {
  local checkout branch directory
  checkout=$HOME/.config/home-manager
  if [[ -n $script ]]; then
    directory=$(dirname -- "$script")
    if [[ -f $directory/flake.nix && -f $directory/nix/home.nix ]]; then
      checkout=$directory
    fi
  fi
  if [[ ! -e $checkout && ! -L $checkout ]]; then
    branch=${HM_BRANCH:-master}
    ensureGit "github:scalar0/home-manager/$branch"
    mkdir -p "$HOME/.config"
    git clone --branch "$branch" https://github.com/scalar0/home-manager.git "$checkout"
  fi
  [[ -f $checkout/flake.nix && -f $checkout/nix/home.nix && -f $checkout/install.sh ]] ||
    fail "Expected a current scalar0/home-manager checkout at $checkout. Check its contents before continuing."
  cd -P -- "$checkout"
  ensureGit .
}

main() {
  local target='' suffix='' preview='' host system nixSystem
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
    --headless)
      suffix=-headless
      shift
      ;;
    --dry-run | -n)
      preview=--dry-run
      shift
      ;;
    *) fail "Unknown argument '$1'. See --help." ;;
    esac
  done

  if [[ -e $HOME/.config/home-manager-profile ]]; then
    fail "Already installed. Run nix run .#switch from the checkout."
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

  # Reuse an installation even if the current shell predates its profile scripts.
  export PATH="$PATH:$HOME/.nix-profile/bin:/nix/var/nix/profiles/default/bin"
  if ! command -v nix >/dev/null; then
    installNix
    command -v nix >/dev/null || fail "Open a new shell and rerun install.sh to finish."
  fi
  export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
  nixSystem=$(nix eval --impure --raw --expr builtins.currentSystem)
  [[ $nixSystem == "$system" ]] ||
    fail "The installed Nix system does not match $system."

  prepareCheckout
  set -- --profile "$target$suffix"
  if [[ -n $preview ]]; then set -- "$@" "$preview"; fi
  exec nix run .#switch -- "$@"
}

# Read the entire function before running commands from a curl pipe.
main "$@"
