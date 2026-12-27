# shellcheck shell=bash
set -euo pipefail

bin=$1
for tool in mergiraf rg fd ast-grep hyperfine xan jq rtk uv bazel aspect dot tmux htop zstd; do
  test -x "$bin/$tool" || {
    echo "Missing tool: $tool" >&2
    exit 1
  }
done
for tool in git git-lfs gh nix op 1password-mcp ssh codex claude; do
  test ! -e "$bin/$tool" || {
    echo "Unexpected host tool: $tool" >&2
    exit 1
  }
done

# Exercise the bundle directly so a tool from the builder's PATH cannot mask a failure.
mkdir sample
echo '{"name":"codex-cloud"}' >sample/input.json
test "$("$bin/fd" --type f --extension json . sample)" = sample/input.json
"$bin/rg" --no-config codex-cloud sample/input.json | "$bin/jq" -e '.name == "codex-cloud"'
