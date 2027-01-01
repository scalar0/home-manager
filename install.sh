#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'HELP'
Usage: ./install.sh [--headless | --portable] [--dry-run]

  Install Nix if missing, prepare the checkout and activate the first generation.
  The default profile uses 1Password desktop integration.
  --headless   Use standard SSH without 1Password desktop integration. Keep the op CLI.
  --portable   Link tools in ~/.local/bin on x86_64 Linux without activating a home.
               Set HM_PORTABLE_ROOT to choose a private store location.
  --dry-run    Preview activation. Nix and checkout setup still run.
               With --portable, print the plan without installing anything.

  The installer detects the profile. Manage a home with nix run .#switch,
  .#update or .#upgrade.
  Rerun --portable to update the portable tools.
HELP
}

fail() {
  printf 'install: %s\n' "$*" >&2
  exit 2
}

# Never source the caller's flake or activate a home.
installPortable() (
  local root=${HM_PORTABLE_ROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/home-manager/portable}
  local flake=github:scalar0/home-manager/${HM_BRANCH:-master}
  local archiveHash=b409c55904c909ac3aeda3fb1253319f86a89ddd1ba31a5dec33d4a06414c72a
  local nixHash=6aaf87aa8f1e0af28d69a857f33683f9000cb844b510feaf501b41ebd3d56e03
  local roots=$root/store/nix/var/nix/gcroots/installer
  local tool tmp var package link resolver
  local bin=$HOME/.local/bin
  local -a network=() nix

  [[ $system == x86_64-linux ]] || fail "--portable requires x86_64 Linux."
  [[ $root == /* && $root != *:* && $root != *';'* ]] ||
    fail "HM_PORTABLE_ROOT must be absolute and contain no library path separators."
  if [[ -n $preview ]]; then
    printf 'Would build %s#portable under %s and link tools in %s without activating Home Manager.\n' "$flake" "$root" "$bin"
    return
  fi

  for tool in curl unzip sha256sum bwrap; do
    command -v "$tool" >/dev/null || fail "--portable requires $tool."
  done
  umask 077
  mkdir -p "$root/store/nix" "$root/cache"
  tmp=$(mktemp -d "$root/.install.XXXXXXXX")
  trap 'rm -rf -- "$tmp"' EXIT

  if ! echo "$nixHash  $root/nix" | sha256sum --check --status 2>/dev/null; then
    curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' \
      -o "$tmp/portable" https://github.com/DavHau/nix-portable/releases/download/v012/nix-portable-x86_64
    echo "$archiveHash  $tmp/portable" | sha256sum --check
    unzip -p "$tmp/portable" 'nix/store/*-nix/bin/nix' >"$tmp/nix"
    echo "$nixHash  $tmp/nix" | sha256sum --check
    chmod 755 "$tmp/nix"
    mv "$tmp/nix" "$root/nix"
  fi

  # Managed hosts can block nested build namespaces. Isolate the build with
  # Bubblewrap, exposing only the store and cache for persistent writes.
  for var in HTTPS_PROXY HTTP_PROXY NO_PROXY https_proxy http_proxy no_proxy; do
    if [[ -n ${!var:-} ]]; then network+=(--setenv "$var" "${!var}"); fi
  done
  # The symlink in /etc needs its target, in /run with systemd-resolved or in /mnt/wsl on WSL2.
  if [[ -L /etc/resolv.conf && -f /etc/resolv.conf ]]; then
    resolver=$(readlink -f /etc/resolv.conf)
    if [[ $resolver == /run/* || $resolver == /mnt/wsl/* ]]; then network+=(--ro-bind "$resolver" "$resolver"); fi
  fi
  nix=(bwrap --die-with-parent --unshare-pid --clearenv "${network[@]}"
    --ro-bind /usr /usr --ro-bind /etc /etc --symlink usr/bin /bin
    --symlink usr/lib /lib --symlink usr/lib64 /lib64 --dev /dev --proc /proc
    --tmpfs /tmp --dir /tmp/home --chdir /tmp --setenv HOME /tmp/home
    --setenv PATH /usr/bin --setenv NIX_SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt
    --bind "$root/cache" /cache --setenv XDG_CACHE_HOME /cache
    --bind "$root/store/nix" /nix --ro-bind "$root/nix" /tools/nix
    /tools/nix --extra-experimental-features 'nix-command flakes' --store local
    --option sandbox false --max-jobs 2 --cores 2)

  # The cleanup below must keep project dev shells, which have no garbage collector roots.
  # Root every path from before this run, except those of the bundle that it replaces.
  rm -rf -- "$roots"
  mkdir -p "$roots"
  if [[ -L $root/current ]]; then
    package=$(readlink "$root/current")
    "${nix[@]}" path-info --all | sort >"$tmp/before"
    "${nix[@]}" path-info --recursive "${package#"$root/store"}" | sort >"$tmp/replaced"
    comm -23 "$tmp/before" "$tmp/replaced" | xargs -r ln -s -t "$roots"
  fi

  "${nix[@]}" build --refresh --no-update-lock-file \
    --out-link /nix/portable "$flake#portable" "$flake#checks.x86_64-linux.portable"

  package="$root/store$(readlink "$root/store/nix/portable")"
  [[ -x $package/bin/fd ]] || fail "Missing portable bundle."
  mkdir -p "$bin" "$root/runtime-cache"
  # Check every destination before making the first link. Reinstallations
  # switch a single pointer, so user-owned commands are never overwritten.
  for tool in "$package"/bin/*; do
    link="$bin/${tool##*/}"
    if [[ -e $link || -L $link ]]; then
      [[ -L $link && $(readlink "$link") == "$root/current/bin/${tool##*/}" ]] ||
        fail "Existing command at $link. Move it before installing."
    fi
  done

  "$package/bin/fd" --version
  "$package/bin/nix" --offline path-info "$(readlink "$root/store/nix/portable")" >/dev/null
  ln -s "$package" "$tmp/current"
  mv -Tf "$tmp/current" "$root/current"
  for tool in "$package"/bin/*; do
    link="$bin/${tool##*/}"
    if [[ ! -L $link ]]; then ln -sT "$root/current/bin/${tool##*/}" "$link"; fi
  done
  for tool in ripgreprc tmux.conf; do
    link="$HOME/.$tool"
    if [[ ! -e $link && ! -L $link ]]; then ln -sT "$root/current/$tool" "$link"; fi
  done
  "${nix[@]}" --option keep-derivations false store gc
  rm -rf -- "$roots"
  printf 'Installed portable tools in %s.\n' "$bin"
  if [[ :$PATH: != *":$bin:"* ]]; then
    printf 'Add %s to PATH.\n' "$bin"
  fi
)

installNix() (
  command -v curl >/dev/null || fail "Install curl first."
  installer=$(mktemp)
  trap 'rm -f -- "$installer"' EXIT
  printf 'Installing Nix. The installer may ask for sudo.\n'
  curl --proto '=https' --tlsv1.2 -fsSL --output "$installer" https://channels.nixos.org/nix-latest/nix-installer
  sh "$installer" install --no-confirm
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

prepareCheckout() {
  local checkout=$HOME/.config/home-manager branch=${HM_BRANCH:-master}
  if [[ ! -e $checkout && ! -L $checkout ]]; then
    ensureGit "github:scalar0/home-manager/$branch"
    mkdir -p "$HOME/.config"
    git clone --branch "$branch" https://github.com/scalar0/home-manager.git "$checkout"
  fi
  [[ -f $checkout/flake.nix && -f $checkout/nix/home.nix ]] ||
    fail "Expected a scalar0/home-manager checkout at $checkout. Check its contents before continuing."
  cd -- "$checkout"
  ensureGit .
}

main() {
  local mode='' preview='' argument host system profile nixSystem
  for argument in "$@"; do
    case $argument in
    --help | -h)
      usage
      exit 0
      ;;
    --headless | --portable)
      [[ -z $mode || $mode == "$argument" ]] || fail "Choose --headless or --portable."
      mode=$argument
      ;;
    --dry-run | -n) preview=--dry-run ;;
    *) fail "Unknown argument '$argument'. See --help." ;;
    esac
  done

  # Reject unsupported hosts before cloning or starting the privileged installer.
  host="$(uname -s)-$(uname -m)"
  case $host in
  Linux-x86_64) system=x86_64-linux ;;
  Linux-aarch64 | Linux-arm64) system=aarch64-linux ;;
  Darwin-arm64 | Darwin-aarch64) system=aarch64-darwin ;;
  *) fail "Unsupported host '$host'." ;;
  esac

  if [[ $mode == --portable ]]; then
    installPortable
    return
  fi
  if [[ -e $HOME/.config/home-manager-profile ]]; then
    fail "Already installed. Run nix run .#switch from the checkout."
  fi

  profile=$system
  if [[ $system == *-linux ]]; then
    case $(uname -r) in
    *[Ww][Ss][Ll]2* | *microsoft-standard*) profile+=-wsl2 ;;
    *[Mm]icrosoft*) fail "WSL1 is unsupported. Use WSL2." ;;
    # A custom WSL2 kernel can have any name, but WSL still creates this directory.
    *) if test -d /run/WSL; then profile+=-wsl2; fi ;;
    esac
  fi
  if [[ $mode == --headless ]]; then profile+=-headless; fi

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
  exec nix run .#switch -- --profile "$profile" ${preview:+"$preview"}
}

# Read the entire function before running commands from a curl pipe.
main "$@"
