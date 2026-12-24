# shellcheck shell=bash
set -euo pipefail
wrapper=$1
export HOME="$TMPDIR/home" PATH="$TMPDIR/bin:$PATH"
mkdir -p "$HOME" "$TMPDIR/bin"
cd "$HOME"
printf '#!%s\n' "$(command -v bash)" >"$TMPDIR/bin/op.exe"
cp "$TMPDIR/bin/op.exe" "$TMPDIR/bin/test-gh"
cat >>"$TMPDIR/bin/op.exe" <<'STUB'
set -eu
[[ $1 == read && $2 == --no-newline && $# == 3 ]]
echo "$3" >>"$TMPDIR/reads"
case ${FAIL-} in
  locked) echo error_fake >&2; exit 1 ;;
  empty) exit 0 ;;
  malformed) echo 'bad input'; exit 0 ;;
esac
case $3 in
  op://VCS/personal/token) printf 'personal_fake' ;;
  op://VCS/work/token) printf 'work_fake' ;;
  *) exit 1 ;;
esac
STUB
cat >>"$TMPDIR/bin/test-gh" <<'STUB'
set -eu
echo called >>"$TMPDIR/calls"
if [[ $1 == --version ]]; then exit 0; fi
[[ -z ${OP_SESSION_test-}${OP_SERVICE_ACCOUNT_TOKEN-}${GITHUB_TOKEN-}${GH_DEBUG-} ]]
[[ $GH_TOKEN == "${GH_IDENTITY-personal}_fake" ]]
[[ $# == 2 && $1 == api && $2 == "argument with spaces" ]]
STUB
chmod +x "$TMPDIR/bin/"*
reject() { if "$@" >>"$TMPDIR/log" 2>&1; then exit 1; fi; }
"$wrapper" --version
GH_IDENTITY=unknown reject "$wrapper" api user
reject "$wrapper" auth login
reject "$wrapper" auth token
reject "$wrapper" auth status --show-token
reject "$wrapper" auth status -t
reject "$wrapper" auth status --json token
test ! -e "$TMPDIR/reads"
export GH_TOKEN=stale GITHUB_TOKEN=stale GH_DEBUG=api OP_SESSION_test=session
"$wrapper" api 'argument with spaces'
GH_IDENTITY=work "$wrapper" api 'argument with spaces'
test "$GH_TOKEN" = stale
test "$(wc -l <"$TMPDIR/reads")" -eq 2
for reason in locked empty malformed; do
  FAIL="$reason" reject "$wrapper" api user
done
test "$(wc -l <"$TMPDIR/calls")" -eq 3
if grep -q '_fake' "$TMPDIR/log"; then exit 1; fi
test -z "$(ls -A)"
