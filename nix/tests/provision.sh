# shellcheck shell=bash
set -euo pipefail
: "${fixture:?}"
app=$1 script=$2 config=$3 system=$4
export HOME="$TMPDIR/test home" PATH="$TMPDIR/bin:$PATH"
mkdir -p "$HOME/.config/git" "$TMPDIR/bin" nix
touch flake.nix nix/home.nix
echo "$system-headless" >"$HOME/.config/home-manager-profile"
"$app" --dry-run
test ! -e "$HOME/.ssh"
cp "$config" "$HOME/.config/git/config"
export GIT_CONFIG_GLOBAL="$HOME/.config/git/config" GIT_CONFIG_NOSYSTEM=1
ssh-keygen -q -t ed25519 -N "" -f "$TMPDIR/key"
printf '#!%s\n' "$(command -v bash)" >"$TMPDIR/bin/op"
cat >>"$TMPDIR/bin/op" <<'STUB'
set -eu
echo "$3" >>"$TMPDIR/reads"
[[ $1 == read && $2 == --no-newline ]]
[[ -z ${LOCKED-} ]] || exit 1
case $3 in
  */name) printf '%s' "${NAME:-A # Name}" ;;
  */email) printf '%s@example.org' "$(basename "$(dirname "$3")")" ;;
  */public\ key) if [[ -n ${BAD-} ]]; then echo "$BAD"; else tr -d '\n' <"$TMPDIR/key.pub"; fi ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$TMPDIR/bin/op"
run() { python3 -I "$script" "$fixture" "$system-headless" op "$@"; }
reject() { if "$@" >log 2>&1; then exit 1; fi; }
run --dry-run
test ! -e "$TMPDIR/reads"
mkdir "$HOME/.ssh"
echo 'Host private' >"$HOME/.ssh/config"
reject run
grep -q 'Host private' "$HOME/.ssh/config"
test ! -e "$TMPDIR/reads"
rm "$HOME/.ssh/config"
run
test "$(wc -l <"$TMPDIR/reads")" -eq 8
if grep -q '/token' "$TMPDIR/reads"; then exit 1; fi
ssh-keygen -lf "$HOME/.ssh/hm-work.pub"
ssh -G -F "$HOME/.ssh/hm-vcs.conf" github-work >ssh-options
grep -q '^identityfile ~/.ssh/hm-work.pub$' ssh-options
grep -q '^hostname github.com$' ssh-options
git init -q repo
cd repo
git remote add origin git@github.com:someone/example
test "$(git config user.name)" = 'A # Name'
test "$(git config user.email)" = personal@example.org
for url in git@github-work:someone/example https://github.com/example-org/example ssh://git@github.com/example-org/example git@github.com:example-org/example; do
  git remote set-url origin "$url"
  test "$(git config user.email)" = work@example.org
done
test "$(git remote get-url origin)" = git@github-work:example-org/example
test "$(git config user.signingkey)" = "$(cut -d' ' -f1,2 "$TMPDIR/key.pub")"
run
LOCKED=yes reject run
BAD='-----BEGIN PRIVATE KEY-----' reject run
NAME=$'broken\nsecret' reject run
if grep -q secret log; then exit 1; fi
test "$(git config user.name)" = 'A # Name'
NAME=Updated run
test "$(git config user.name)" = Updated
echo unmanaged >"$HOME/.ssh/other"
ln -sf other "$HOME/.ssh/hm-work.pub"
reject run
test "$(cat "$HOME/.ssh/other")" = unmanaged

# WSL uses Windows SSH and keeps Git metadata on the Linux side.
export HOME="$TMPDIR/linux" WIN="$TMPDIR/Windows Profile"
mkdir -p "$HOME" "$WIN"
for tool in cmd.exe wslpath; do
  printf '#!%s\necho "%s"\n' "$(command -v bash)" "$WIN" >"$TMPDIR/bin/$tool"
  chmod +x "$TMPDIR/bin/$tool"
done
ln -s op "$TMPDIR/bin/op.exe"
python3 -I "$script" "$fixture" x86_64-linux-wsl2 op.exe
python3 -I "$script" "$fixture" x86_64-linux-wsl2-headless op.exe
test -s "$WIN/.ssh/hm-work.pub"
test -s "$HOME/.config/git/hm-work.gitconfig"
test ! -e "$HOME/.ssh"
test ! -e "$WIN/.config"
