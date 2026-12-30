# shellcheck shell=bash
set -euo pipefail

# The generation checks cannot exercise host detection or a real switch.
# Simulate the host, downloads and Nix CLI without installing or activating anything.
checkout=$(cd "$1" && pwd -P)
work=$(mktemp -d)
export HOME="$work/home"
unset HM_BRANCH HM_PORTABLE_ROOT HM_CLOUD_ROOT XDG_DATA_HOME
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
  run)
    [[ $PWD == "$EXPECTED_CHECKOUT" ]]
    echo "$*" >>"$LOG"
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
touch "$5/flake.nix" "$5/nix/home.nix" "$5/install.sh"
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

script=$checkout/install.sh
switch='run .#switch -- --profile '
export SYSTEM KERNEL
KERNEL=25.0.0
SYSTEM=x86_64-darwin
reject
SYSTEM=aarch64-darwin
reject --portable --dry-run
expect "$switch$SYSTEM"
expect "$switch$SYSTEM" --desktop --target aarch64-apple-darwin
expect "$switch$SYSTEM-headless" --target aarch64-apple-darwin --headless
reject --target aarch64-darwin-wsl2

for arch in aarch64 x86_64; do
  SYSTEM=$arch-linux
  if [[ $arch == aarch64 ]]; then reject --portable --dry-run; fi
  KERNEL=6.14.0-generic
  expect "$switch$SYSTEM"
  expect "$switch$SYSTEM" --target "$arch-unknown-linux" --desktop
  expect "$switch$SYSTEM-headless" --headless --target "$arch-unknown-linux"
  expect "$switch$SYSTEM-wsl2" --target "$arch-unknown-linux-wsl2"
  KERNEL=6.6.87.2-microsoft-standard-WSL2
  expect "$switch$SYSTEM-wsl2"
  expect "$switch$SYSTEM-wsl2 --dry-run" --desktop --dry-run
  expect "$switch$SYSTEM-wsl2-headless" --headless
  expect "$switch$SYSTEM" --target "$SYSTEM"
done

KERNEL=5.4.72-microsoft-standard
expect "$switch$SYSTEM-wsl2 --dry-run" --dry-run
reject --desktop --headless
reject --headless --desktop
reject --target codex-cloud --dry-run
reject --target --portable
reject --portable --target "$SYSTEM" --dry-run
reject --target "$SYSTEM" --portable --dry-run
reject --desktop --portable --dry-run
reject --portable --headless --dry-run
reject switch
reject update
reject upgrade
reject --upgrade
reject --target
KERNEL=4.4.0-Microsoft
reject
SYSTEM=riscv64-linux
reject

# A standalone download must clone once and reuse the checkout without a pull.
SYSTEM=x86_64-linux
KERNEL=6.14.0
script=$work/download.sh
cp "$checkout/install.sh" "$script"
export EXPECTED_CHECKOUT="$HOME/.config/home-manager"
expect "clone
$switch$SYSTEM"
expect "$switch$SYSTEM"
mv "$EXPECTED_CHECKOUT/install.sh" "$work/saved"
reject
mv "$work/saved" "$EXPECTED_CHECKOUT/install.sh"
echo "$SYSTEM-headless" >"$HOME/.config/home-manager-profile"
reject

# Portable setup is independent of saved profiles and provider workspace paths.
HM_PORTABLE_ROOT=relative reject --portable --dry-run
HM_PORTABLE_ROOT=/tmp/a:b reject --portable --dry-run
: >"$LOG"
plan=$(bash "$script" --portable --dry-run)
[[ $plan == *"$HOME/.local/share/home-manager/portable"* && ! -e $HOME/.local ]]
plan=$(XDG_DATA_HOME="$work/data" bash "$script" -n --portable)
[[ $plan == *"$work/data/home-manager/portable"* && ! -e $work/data ]]
plan=$(HM_CLOUD_ROOT="$work/previous" bash "$script" --portable -n)
[[ $plan == *"$work/previous"* && ! -e $work/previous ]]
# Ignore an unrelated installation with a similarly named current link.
mkdir -p "$HOME/.local/bin" "$work/other"
ln -s "$work/other/tools" "$work/other/current"
for tool in fd nix; do ln -s "$work/other/current/bin/$tool" "$HOME/.local/bin/$tool"; done
plan=$(bash "$script" --portable -n)
[[ $plan == *"$HOME/.local/share/home-manager/portable"* ]]
export HM_PORTABLE_ROOT="$work/portable"
plan=$(HM_BRANCH=feature/tools HM_CLOUD_ROOT="$work/previous" bash -s -- --portable --dry-run <"$script")
[[ $plan == *github:scalar0/home-manager/feature/tools#portable* && $plan == *"$HM_PORTABLE_ROOT"* ]]
[[ ! -e $HM_PORTABLE_ROOT && ! -s $LOG ]]

# A corrupt download must stop before extraction or execution.
mkdir portable-stubs
printf '#!%s\n' "$(command -v bash)" >portable-stubs/curl
cat >>portable-stubs/curl <<'STUB'
set -eu
while [[ $1 != -o ]]; do shift; done
echo corrupt >"$2"
touch "$HOME/downloaded"
STUB
for tool in bwrap unzip; do
  printf '#!%s\necho unexpected >>"%s"\nexit 1\n' "$(command -v bash)" "$LOG" >"portable-stubs/$tool"
done
chmod +x portable-stubs/*
PATH="$work/portable-stubs:$PATH" reject --portable
[[ -f $HOME/downloaded && ! -e $HM_PORTABLE_ROOT/nix && ! -e $HM_PORTABLE_ROOT/run ]]
unset HM_PORTABLE_ROOT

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
  touch flake.nix nix/home.nix install.sh
  export MOVE
  MOVE=$(command -v mv)
  : >"$LOG"
  cat "$script" | PATH=$work bash -s -- --headless --dry-run
  diff -u <(echo "apt-get update
apt-get install -y --no-install-recommends xz-utils
install --daemon --yes
git-from-nix
clone
$switch$SYSTEM-headless --dry-run") "$LOG"
fi
