# shellcheck shell=bash
set -euo pipefail

# Run the built flake apps in a minimal checkout.
# Only the final Nix calls are simulated to avoid updates or activations.
switch=$1
update=$2
upgrade=$3
system=$4
work=$(mktemp -d)
export HOME=$work PATH="$work/bin:$PATH" LOG="$work/log"
mkdir -p "$work/bin" "$HOME/.config/home-manager"
cd "$HOME/.config/home-manager"
printf '#!%s\n' "$(command -v bash)" >"$work/bin/nix"
cat >>"$work/bin/nix" <<'STUB'
set -eu
[[ $PWD == "$HOME/.config/home-manager" ]]
echo "$*" >>"$LOG"
if [[ $2 == .#update && ${FAIL_UPDATE-} == yes ]]; then exit 1; fi
STUB
chmod +x "$work/bin/nix"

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
# Another directory would apply a checkout that the agent settings do not link to.
(cd "$work" && reject "$switch" --profile "$system")
expect "$apply$system-headless --dry-run" "$switch" --profile "$system-headless" --dry-run
[[ ! -e $HOME/.config/home-manager-profile ]]
echo "$system-headless" >"$HOME/.config/home-manager-profile"
expect "$apply$system-headless" "$switch"
expect "$apply$system --dry-run" "$switch" --profile "$system" --dry-run
reject "$update" --unknown
expect "run .#update --
run .#switch -- --profile $system-headless" "$upgrade"
expect "run .#update -- --agents
run .#switch -- --profile $system-headless" "$upgrade" --agents
: >"$LOG"
if FAIL_UPDATE=yes "$upgrade"; then exit 1; fi
[[ $(cat "$LOG") == 'run .#update --' ]]

if [[ $system == *-linux ]]; then
  echo "$system-wsl2-headless" >"$HOME/.config/home-manager-profile"
  expect "$apply$system-wsl2-headless" "$switch"
  expect "$apply$system-wsl2" "$switch" --profile "$system-wsl2"
fi
