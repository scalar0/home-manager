# shellcheck shell=bash
set -euo pipefail

# Run the built flake apps in a checkout with no installation script.
# Only the final Nix calls are simulated to avoid updates or activations.
switch=$1
update=$2
upgrade=$3
system=$4
work=$(mktemp -d)
cd "$work"
export HOME=$work PATH="$work/bin:$PATH" LOG="$work/log"
unset HM_UPGRADE
mkdir -p bin nix .config
touch flake.nix nix/home.nix
printf '#!%s\n' "$(command -v bash)" >bin/nix
cat >>bin/nix <<'STUB'
set -eu
[[ $HM_CHECKOUT == "$PWD" ]]
echo "${HM_UPGRADE:-0} $*" >>"$LOG"
if [[ $1 == flake && ${FAIL_UPDATE-} == yes ]]; then exit 1; fi
STUB
chmod +x bin/nix

expect() {
  local expected=$1
  shift
  : >"$LOG"
  "$@"
  diff -u <(echo "$expected") "$LOG"
}

reject() {
  : >"$LOG"
  if "$@"; then
    echo "Unexpected success for $*" >&2
    exit 1
  fi
  [[ ! -s $LOG ]]
}

apply='run .#home-manager -- switch -b pre-hm --impure --flake .#'
reject "$switch"
reject "$upgrade"
reject "$switch" --profile invalid
expect "0 $apply$system-headless --dry-run" "$switch" --profile "$system-headless" --dry-run
[[ ! -e .config/home-manager-profile ]]
echo "$system-headless" >.config/home-manager-profile
expect "0 $apply$system-headless" "$switch"
expect "1 $apply$system-headless --dry-run" "$switch" --upgrade --dry-run
expect "0 $apply$system --dry-run" "$switch" --profile "$system" --dry-run
expect '0 flake update' "$update"
reject "$update" --upgrade
expect "0 flake update
0 run .#switch -- --upgrade --profile $system-headless" "$upgrade"
: >"$LOG"
if FAIL_UPDATE=yes "$upgrade"; then exit 1; fi
[[ $(cat "$LOG") == '0 flake update' ]]

if [[ $system == *-linux ]]; then
  echo "$system-wsl2-headless" >.config/home-manager-profile
  expect "0 $apply$system-wsl2-headless" "$switch"
  ln -s /mnt/c/Users/me/.config/git .config/git
  reject "$switch"
  expect "0 $apply$system-wsl2" "$switch" --profile "$system-wsl2"
fi
