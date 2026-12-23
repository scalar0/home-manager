# shellcheck shell=bash
set -euo pipefail

if (($# > 1)) || [[ $# == 1 && $1 != --agents ]]; then
  echo 'Usage: nix run .#update [-- --agents]' >&2
  exit 2
fi

stage=$(mktemp -d ./.update.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT

fetch() {
  curl --proto '=https' --tlsv1.2 --fail --silent --show-error --location --retry 2 --max-time 60 "$1"
}

base=https://downloads.claude.ai/claude-code-releases
version=$(fetch "$base/latest")
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo 'Expected a stable Claude Code version.' >&2
  exit 1
fi
fetch "$base/$version/manifest.zst.json" >"$stage/claude"
fetch https://releases.openai.com/codex/channels/latest >"$stage/codex"

# Keep just the artifacts that the supported hosts consume.
jq -en --arg version "$version" --slurpfile claude "$stage/claude" --slurpfile codex "$stage/codex" '
  def require($ok; $message): if $ok then . else error($message) end;
  def checksum: require(test("^[a-f0-9]{64}$"); "Invalid SHA-256 checksum");
  $claude | require(length == 1 and .[0].version == $version; "Invalid Claude Code manifest") |
  $codex | require(length == 1 and (.[0].tag_name | test("^rust-v[0-9]+[.][0-9]+[.][0-9]+$")); "Invalid Codex release") |
  {
    claude: {
      version: $version,
      platforms: (["darwin-arm64", "linux-arm64", "linux-x64"] | map(
        . as $key | $claude[0].platforms[$key] |
        require(.binary == "claude.zst"; "Missing Claude Code for " + $key) |
        {key: $key, value: {binary, checksum: (.checksum | checksum)}}
      ) | from_entries)
    },
    codex: {
      version: ($codex[0].tag_name | ltrimstr("rust-v")),
      sha256: (["aarch64-apple-darwin", "aarch64-unknown-linux-musl", "x86_64-unknown-linux-musl"] | map(
        . as $key | [ $codex[0].assets[] | select(.name == ("codex-package-" + $key + ".tar.gz")) ] |
        require(length == 1 and (.[0].digest | startswith("sha256:")); "Invalid Codex asset for " + $key) |
        {key: $key, value: (.[0].digest | ltrimstr("sha256:") | checksum)}
      ) | from_entries)
    }
  }
' >"$stage/agents.lock.json"

if (($# == 0)); then
  cp flake.lock "$stage/flake.lock"
  nix flake update --output-lock-file "$stage/flake.lock"
fi

pins=nix/agents.lock.json
if [[ -f $stage/flake.lock ]]; then
  cp flake.lock "$stage/previous"
  mv "$stage/flake.lock" flake.lock
fi
if ! mv "$stage/agents.lock.json" "$pins"; then
  if [[ -f $stage/previous ]]; then mv "$stage/previous" flake.lock; fi
  exit 1
fi
jq -r '"Codex \(.codex.version), Claude Code \(.claude.version)"' "$pins"
