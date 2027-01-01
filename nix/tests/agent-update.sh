# shellcheck shell=bash
set -euo pipefail

update=$1
pins=$2
HOME=$(mktemp -d)
export HOME
mkdir -p "$HOME/.config/home-manager/nix"
cd "$HOME/.config/home-manager"
echo old >flake.lock

# Only the network boundaries are simulated. Exercise the built update app.
jq '.claude' "$pins" >claude
jq '.codex | {
  tag_name: ("rust-v" + .version),
  assets: (.sha256 | to_entries | map({
    name: ("codex-package-" + .key + ".tar.gz"), digest: ("sha256:" + .value)
  }))
}' "$pins" >codex
curl() {
  case ${!#} in
  https://downloads.claude.ai/claude-code-releases/latest) jq -r .version claude ;;
  https://downloads.claude.ai/claude-code-releases/*/manifest.zst.json) cat claude ;;
  https://releases.openai.com/codex/channels/latest) cat codex ;;
  *) return 1 ;;
  esac
}
nix() {
  [[ $1 == flake && $2 == update && $3 == --output-lock-file ]] || return 1
  echo new >"$4"
  [[ -z ${FAIL_UPDATE-} ]]
}
export -f curl nix

"$update" --agents
cmp nix/agents.lock.json "$pins"
[[ $(cat flake.lock) == old ]]
"$update"
cmp nix/agents.lock.json "$pins"
[[ $(cat flake.lock) == new ]]

# A partial release or a failed flake update must preserve both files.
echo saved >nix/agents.lock.json
echo old >flake.lock
reject() {
  if "$update"; then exit 1; fi
  [[ $(cat flake.lock) == old && $(cat nix/agents.lock.json) == saved ]]
}
FAIL_UPDATE=yes reject
cp codex valid
jq 'del(.assets[0])' codex >tmp && mv tmp codex
reject
mv valid codex
jq '.platforms["linux-arm64"].checksum = "invalid"' claude >tmp && mv tmp claude
reject
