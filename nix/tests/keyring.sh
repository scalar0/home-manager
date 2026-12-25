# shellcheck shell=bash
set -euo pipefail

unlock=$1 system=$2 codex=$3 config=$4
export HOME=$TMPDIR/home XDG_RUNTIME_DIR=$TMPDIR/runtime PATH="$TMPDIR:$PATH"
umask 077
mkdir -p "$HOME/.config" "$HOME/.codex" "$XDG_RUNTIME_DIR" nix
touch flake.nix nix/home.nix
cp "$config" "$HOME/.codex/config.toml"
printf '#!%s\n' "$(command -v bash)" >"$TMPDIR/op.exe"
cat >>"$TMPDIR/op.exe" <<'STUB'
set -eu
touch "$TMPDIR/read"
[[ $1 == read && $2 == --no-newline && $3 == 'op://Private/WSL Keyring/password' ]]
if [[ -z ${EMPTY-} ]]; then printf synthetic-keyring-password; fi
STUB
chmod +x "$TMPDIR/op.exe"
reject() { if "$@"; then exit 1; fi; }

echo "$system-headless" >"$HOME/.config/home-manager-profile"
reject "$unlock"
test ! -e "$TMPDIR/read"
echo "$system-wsl2-headless" >"$HOME/.config/home-manager-profile"
reject "$unlock" invalid
test ! -e "$TMPDIR/read"
EMPTY=1 reject "$unlock"
test ! -e "$HOME/.local/share/keyrings/login.keyring"

"$unlock"
printf 'synthetic-test-only' | "$codex" login --with-api-key
test -s "$HOME/.local/share/keyrings/login.keyring"
test ! -e "$HOME/.codex/auth.json"
if grep -rFq synthetic-test-only "$HOME"; then exit 1; fi
echo "$system-wsl2" >"$HOME/.config/home-manager-profile"
rm "$TMPDIR/read"
"$unlock"
test ! -e "$TMPDIR/read"
