# shellcheck shell=bash
set -euo pipefail

warnings=
run() { "$@"; }
warnEcho() { warnings+="$*"$'\n'; }
fail() {
  echo "ensureLink: $*" >&2
  exit 1
}
# shellcheck source=/dev/null
source "$1"

work=$(mktemp -d)
cd "$work"
mkdir source other
expectLink() { [[ $(readlink -- "$1") == "$work/source" ]] || fail "$1 does not point to the source."; }

ensureLink "$work/source" "$work/new/parent/link"
expectLink new/parent/link
ensureLink "$work/source" "$work/new/parent/link"
[[ -z $warnings ]] || fail "a correct link caused a warning."

ln -s "$work/other" stale
ensureLink "$work/source" "$work/stale"
expectLink stale
[[ -d other ]] || fail "the old link target is gone."

mkdir empty
ensureLink "$work/source" "$work/empty"
expectLink empty

# An older backup must not stop the switch, and both files must stay.
echo edited >settings
echo older >settings.pre-hm
ensureLink "$work/source" "$work/settings"
expectLink settings
[[ $(cat settings.pre-hm) == older ]] || fail "the older backup changed."
[[ $(cat settings.pre-hm-*) == edited ]] || fail "the edited file is lost."

mkdir full
echo data >full/file
warnings=
ensureLink "$work/source" "$work/full"
[[ ! -L full && $(cat full/file) == data ]] || fail "a directory with files changed."
[[ -n $warnings ]] || fail "a skipped link caused no warning."
