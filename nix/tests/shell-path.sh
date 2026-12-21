# shellcheck shell=bash
set -euo pipefail

bashrc=$1
profile=$2
project=/project/bin
HOME=$(mktemp -d)
export HOME

expectFirst() {
  local expected=$1 first
  shift
  # shellcheck disable=SC2016
  first=$(env "$@" PATH="$project:$profile:$PATH" TERM=dumb \
    bash --rcfile "$bashrc" -ic 'printf "%s\n" "first=${PATH%%:*}"' 2>/dev/null | sed -n 's/^first=//p')
  if [[ $first != "$expected" ]]; then
    echo "PATH starts with '$first' and not with '$expected' for: ${*:-no project}" >&2
    exit 1
  fi
}

expectFirst "$profile" -u DIRENV_DIFF -u IN_NIX_SHELL
expectFirst "$project" -u IN_NIX_SHELL DIRENV_DIFF=set
expectFirst "$project" -u DIRENV_DIFF IN_NIX_SHELL=impure
