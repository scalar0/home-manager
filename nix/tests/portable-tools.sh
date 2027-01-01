# shellcheck shell=bash
set -euo pipefail

# Usage: portable-tools.sh BIN TOOL...
bin=$1
shift
export HOME=$PWD LC_ALL=C
# Without a writable cache, the wrappers use a directory that only the installer creates.
mkdir .cache
diff -u <(printf '%s\n' nix "$@" | sort) <(ls "$bin")
for tool in git git-lfs gh op 1password-mcp ssh codex claude; do
  test ! -e "$bin/$tool" || {
    echo "Unexpected host tool: $tool" >&2
    exit 1
  }
done

# Run the wrappers by path, so a tool from the builder's PATH cannot mask a failure.
# The Nix sandbox has no /bin/bash for their shebang.
run() { bash "$bin/$1" "${@:2}"; }
# Exercise Bazelisk without fetching a Bazel release.
printf '#!%s\necho "$@"\n' "$(type -P bash)" >bazel-release
chmod +x bazel-release
for tool in "$@"; do
  case $tool in
  dot | tmux) run "$tool" -V ;;
  bazel) USE_BAZEL_VERSION=$PWD/bazel-release run bazel version | grep -Fx version ;;
  *) run "$tool" --version ;;
  esac
done

mkdir sample
echo '{"name":"portable"}' >sample/input.json
test "$(run fd --type f --extension json . sample)" = sample/input.json
run rg --no-config portable sample/input.json | run jq -e '.name == "portable"'
# Graphviz loads its layout and SVG plugins only for a real graph.
echo 'digraph G { a -> b }' | run dot -Tsvg | grep '<svg'
