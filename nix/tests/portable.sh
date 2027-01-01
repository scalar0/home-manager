# shellcheck shell=bash
# Run in a new shell outside the build namespace, with the installed PATH.
set -Eeuo pipefail
trap 'echo "${BASH_SOURCE[0]}:$LINENO failed" >&2' ERR
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
# Exercise Bazelisk without fetching a Bazel release. The host echo can be a multi-call
# program that rejects the name bazel.
printf '#!/bin/bash\necho "$@"\n' >bazel-release
chmod +x bazel-release
# The flake check compares the bundle with the tool list, so read the names from the bundle.
bundle=$(dirname "$(readlink "$HOME/.local/bin/nix")")
for path in "$bundle"/*; do
  tool=${path##*/}
  [[ $(command -v "$tool") == "$HOME/.local/bin/$tool" ]] || {
    echo "Expected the installed $tool on PATH" >&2
    exit 1
  }
  case $tool in
  dot | tmux) "$tool" -V ;;
  bazel) USE_BAZEL_VERSION=$PWD/bazel-release bazel version | grep -Fx version ;;
  *) "$tool" --version ;;
  esac
done

mkdir -p .hidden node_modules
echo '{"name":"portable"}' >.hidden/input.json
cp .hidden/input.json node_modules/copy.json
[[ $(rg --files-with-matches portable .) == ./.hidden/input.json ]]
fd -H --type f '^input[.]json$' | grep -Fx .hidden/input.json
jq -e '.name == "portable"' .hidden/input.json
echo 'var a = 1;' | ast-grep run --lang js --pattern 'var a = 1' --stdin
echo 'digraph G { a -> b }' | dot -Tsvg >graph.svg
grep -q '<svg' graph.svg
uv --offline run --no-project --python /usr/bin/python3 python -c 'import sys; print(sys.executable)'
[[ $(echo sample | zstd -q -c | zstd -dc) == sample ]]
[[ $(printf 'a,b\n1,2\n' | xan select b) == $'b\n2' ]]

# Evaluate a local flake without Git, network access or a writable home cache.
mkdir 'local flake'
echo '{ outputs = { self }: { message = "portable nix"; }; }' >'local flake/flake.nix'
cd 'local flake'
export XDG_CACHE_HOME=/dev/null
[[ $(nix eval --offline --raw path:.#message) == 'portable nix' ]]
sourcePath=$(nix flake metadata --offline --json path:. | jq -er .path)
# The path is relative to /nix, which only Nix mounts. Read it from the private store.
store=$(readlink -f "$HOME/.local/bin/nix")
cmp flake.nix "${store%/nix/store/*}$sourcePath/flake.nix"
