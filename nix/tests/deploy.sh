# shellcheck shell=bash
set -euo pipefail

# The generation checks cannot exercise host detection or a real switch.
# Simulate the host, downloads and Nix CLI without installing or activating anything.
checkout=$(cd "$1" && pwd -P)
work=$(mktemp -d)
export HOME="$work/home"
unset HM_BRANCH
cd "$work"
export PATH="$work:$PATH" LOG="$work/log" EXPECTED_CHECKOUT="$checkout"
export NIX_CONFIG='warn-dirty = false'
printf '#!%s\n' "$(command -v bash)" >./uname
cat >>./uname <<'STUB'
case $1 in
  -s) if [[ $SYSTEM == *-darwin ]]; then echo Darwin; else echo Linux; fi ;;
  -m) if [[ $SYSTEM == aarch64-darwin ]]; then echo arm64; else echo "${SYSTEM%-*}"; fi ;;
  -r) echo "$KERNEL" ;;
  *) exit 1 ;;
esac
STUB
printf '#!%s\n' "$(command -v bash)" >nix
cat >>nix <<'STUB'
set -eu
[[ $NIX_CONFIG == $'warn-dirty = false\nextra-experimental-features = nix-command flakes' ]]
case $1 in
  eval)
    [[ $* == 'eval --impure --raw --expr builtins.currentSystem' ]]
    echo "$SYSTEM"
    ;;
  build)
    [[ $* == "build --no-link --print-out-paths --inputs-from github:scalar0/home-manager/${HM_BRANCH:-master} nixpkgs#git" ]]
    echo git-from-nix >>"$LOG"
    echo "$HOME/git"
    ;;
  flake|run)
    [[ $PWD == "$EXPECTED_CHECKOUT" && $HM_CHECKOUT == "$PWD" ]]
    echo "$HM_UPGRADE $*" >>"$LOG"
    if [[ $1 == flake && ${FAIL_UPDATE-} == yes ]]; then exit 1; fi
    ;;
  *) exit 1 ;;
esac
STUB
chmod +x nix uname
printf '#!%s\n' "$(command -v bash)" >./git
cat >>./git <<'STUB'
set -eu
[[ $* == "clone --branch ${HM_BRANCH:-master} https://github.com/scalar0/home-manager.git $EXPECTED_CHECKOUT" ]]
echo clone >>"$LOG"
mkdir -p "$5/nix"
touch "$5/flake.nix" "$5/nix/home.nix" "$5/deploy.sh"
STUB
chmod +x git

expect() {
  local expected=$1
  shift
  : >"$LOG"
  bash "$script" "$@"
  diff -u <(echo "$expected") "$LOG"
}

reject() {
  : >"$LOG"
  if bash "$script" "$@"; then
    echo "Unexpected success for $*" >&2
    exit 1
  fi
  [[ ! -s $LOG ]]
}

script=$checkout/deploy.sh
switch='run .#home-manager -- switch -b pre-hm --impure --flake .#'
export SYSTEM KERNEL
KERNEL=25.0.0
SYSTEM=x86_64-darwin
reject
SYSTEM=aarch64-darwin
expect "0 $switch$SYSTEM"
expect "0 $switch$SYSTEM" --target aarch64-apple-darwin
reject --target aarch64-darwin-wsl2

for arch in aarch64 x86_64; do
  SYSTEM=$arch-linux
  KERNEL=6.14.0-generic
  expect "0 $switch$SYSTEM"
  expect "0 $switch$SYSTEM" --target "$arch-unknown-linux"
  expect "0 $switch$SYSTEM-wsl2" --target "$arch-unknown-linux-wsl2"
  KERNEL=6.6.87.2-microsoft-standard-WSL2
  expect "0 $switch$SYSTEM-wsl2"
  expect "0 $switch$SYSTEM" --target "$SYSTEM"
done

mkdir -p "$HOME/.config"
ln -s /mnt/c/Users/me/.config/git "$HOME/.config/git"
reject --target "$SYSTEM"
unlink "$HOME/.config/git"
KERNEL=5.4.72-microsoft-standard
expect "1 $switch$SYSTEM-wsl2 --dry-run" switch --upgrade -- --dry-run
expect "0 $switch$SYSTEM-wsl2 --dry-run" switch --dry-run
expect '0 flake update' update
expect "0 flake update
1 $switch$SYSTEM-wsl2" upgrade
if FAIL_UPDATE=yes bash "$checkout/deploy.sh" upgrade; then
  echo "Upgrade succeeded after a failed update." >&2
  exit 1
fi
[[ $(tail -n1 "$LOG") == "0 flake update" ]]
reject upgrade --target aarch64-apple-darwin
reject update --upgrade
reject --target
KERNEL=4.4.0-Microsoft
reject
SYSTEM=riscv64-linux
reject

# A standalone download must clone once and reuse the checkout without a pull.
SYSTEM=x86_64-linux
KERNEL=6.14.0
script=$work/download.sh
cp "$checkout/deploy.sh" "$script"
export EXPECTED_CHECKOUT="$HOME/.config/home-manager"
expect "clone
0 $switch$SYSTEM"
expect "0 $switch$SYSTEM"
mv "$EXPECTED_CHECKOUT/deploy.sh" "$work/saved"
reject
mv "$work/saved" "$EXPECTED_CHECKOUT/deploy.sh"

# Pipe the script from an unrelated flake with no Git, Nix or xz on PATH.
# Keep the real installer and package manager out of this test.
if [[ ! -x /nix/var/nix/profiles/default/bin/nix ]]; then
  for tool in bash sh rm mktemp dirname mkdir touch diff; do
    ln -s "$(command -v "$tool")" "$work/$tool"
  done
  printf '#!%s\n' "$(command -v bash)" >./curl
  cat >>./curl <<'STUB'
set -eu
[[ $* == "--proto =https --tlsv1.2 -fsSL --output $6 https://nixos.org/nix/install" ]]
echo 'echo "install $*" >>"$LOG"' >"$6"
echo '"$MOVE" "$HOME/pending" "$HOME/.nix-profile/bin/nix"' >>"$6"
STUB
  printf '#!%s\n' "$(command -v bash)" >./sudo
  cat >>./sudo <<'STUB'
echo "$*" >>"$LOG"
STUB
  chmod +x curl sudo
  ln -s sudo apt-get
  export HOME="$work/fresh" HM_BRANCH=refactor/platform-deployment
  export EXPECTED_CHECKOUT="$HOME/.config/home-manager"
  mkdir -p "$HOME/.nix-profile/bin" "$HOME/git/bin"
  mv ./nix "$HOME/pending"
  mkdir nix
  mv git "$HOME/git/bin/git"
  touch flake.nix nix/home.nix deploy.sh
  export MOVE
  MOVE=$(command -v mv)
  : >"$LOG"
  cat "$script" | PATH=$work bash -s -- --dry-run
  diff -u <(echo "apt-get update
apt-get install -y --no-install-recommends xz-utils
install --daemon --yes
git-from-nix
clone
0 $switch$SYSTEM --dry-run") "$LOG"
fi
