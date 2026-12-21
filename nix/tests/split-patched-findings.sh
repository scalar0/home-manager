# shellcheck shell=bash
set -euo pipefail

cat >derivations.json <<'JSON'
{
  "derivations": {
    "a.drv": {"outputs": {"out": {"path": "aaa-lib-1"}}, "structuredAttrs": {"patches": ["/nix/store/x-CVE-2026-1000.patch"]}, "env": {}},
    "b.drv": {"outputs": {"out": {"path": "/nix/store/bbb-tool-1"}}, "env": {"patches": "/nix/store/y-fix.patch /nix/store/z-tool-CVE-2026-2000-part.patch?rev=1"}},
    "c.drv": {"outputs": {"out": {}}, "env": {}}
  }
}
JSON
jq -n '
  def finding($id; $path): {vulnerability: {id: $id}, artifact: {locations: [{path: "/nix/var/nix/db/db.sqlite"}, {path: $path}]}};
  {matches: [
    finding("CVE-2026-1000"; "/nix/store/aaa-lib-1"),
    finding("CVE-2026-2000"; "/nix/store/bbb-tool-1"),
    finding("CVE-2026-100"; "/nix/store/aaa-lib-1"),
    finding("CVE-2026-3000"; "/nix/store/bbb-tool-1"),
    finding("CVE-2026-1000"; "/nix/store/ccc-unknown-1")
  ]}' >report.json

actual=$(jq -c --slurpfile derivations derivations.json -f "$1" report.json |
  jq -c '[.patched, .matches] | map(map(.vulnerability.id))')
expected='[["CVE-2026-1000","CVE-2026-2000"],["CVE-2026-100","CVE-2026-3000","CVE-2026-1000"]]'
if [[ $actual != "$expected" ]]; then
  printf 'Expected %s\nActual   %s\n' "$expected" "$actual" >&2
  exit 1
fi
