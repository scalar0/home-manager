#!/usr/bin/env bash
set -euo pipefail

base=$(realpath "${1:?Set the base checkout path.}")
compare=0
candidate=$base
if (($# > 1)); then
  compare=1
  candidate=$(realpath "$2")
fi
policy_dir=$(dirname "$(realpath "$0")")
scratch=$(mktemp -d)
store="$scratch/store"

remove_store() {
  if [[ -d $store ]]; then
    find "$store" -type d -exec chmod u+w {} +
    rm -rf "$store"
  fi
}

trap 'remove_store; rm -rf "$scratch"' EXIT

scan_generation() {
  local checkout=$1 report=$2 generation
  generation=$(nix build --no-update-lock-file --no-link --print-out-paths "$checkout#checks.x86_64-linux.home")

  # The local build has unsigned outputs. Copy them to a temporary store for cataloging.
  nix copy --no-check-sigs --quiet --to "$store" "$generation"
  syft scan "dir:$store" --select-catalogers nix -o syft-json >"$scratch/sbom.json"
  if ! jq -e 'any(.artifacts[]; .type == "nix")' "$scratch/sbom.json" >/dev/null; then
    echo "Syft found no Nix packages in the Home Manager generation." >&2
    return 1
  fi
  remove_store

  grype "sbom:$scratch/sbom.json" -o json >"$scratch/grype.json"
  nix derivation show --no-update-lock-file --recursive "$checkout#checks.x86_64-linux.home" >"$scratch/derivations.json"
  jq --slurpfile derivations "$scratch/derivations.json" -f "$policy_dir/split-patched-findings.jq" \
    "$scratch/grype.json" >"$report"
}

cd "$scratch"
export GRYPE_DB_CACHE_DIR="$scratch/grype-db"
export GRYPE_DB_REQUIRE_UPDATE_CHECK=true
export GRYPE_MATCH_STOCK_USING_CPES=true
export GRYPE_BY_CVE=true
grype db update
export GRYPE_DB_AUTO_UPDATE=false

if ((compare)); then
  scan_generation "$base" "$scratch/base.json"
  finding_kind='new vulnerabilities'
else
  printf '%s\n' '{"matches":[]}' >"$scratch/base.json"
  finding_kind='vulnerabilities'
fi
scan_generation "$candidate" "$scratch/candidate.json"

jq -s -f "$policy_dir/new-grype-findings.jq" "$scratch/base.json" "$scratch/candidate.json" >"$scratch/new.json"
finding_count=$(jq 'length' "$scratch/new.json")

write_table() {
  echo '```text'
  printf 'Severity\tAdvisory\tPackage\tVersion\tSource\n'
  jq -r '.[] | [.severity, .id, .package, .version, .url] | @tsv' "$1"
  echo '```'
}

write_patched_report() {
  jq '{matches: .patched}' "$scratch/candidate.json" |
    jq -s -f "$policy_dir/new-grype-findings.jq" <(echo '{"matches":[]}') - >"$scratch/patched.json"
  if jq -e 'length > 0' "$scratch/patched.json" >/dev/null; then
    echo
    echo '### Findings with a Nixpkgs patch'
    echo
    echo 'A patch in the derivation names each advisory. These findings do not fail the scan.'
    echo
    write_table "$scratch/patched.json"
  fi
}

write_report() {
  echo '### Vulnerability analysis'
  echo
  if ((finding_count == 0)); then
    printf 'Grype found no %s in the Home Manager runtime closure.\n' "$finding_kind"
    return
  fi

  printf 'Grype found %s in the Home Manager runtime closure (%s).\n' "$finding_kind" "$finding_count"
  echo
  write_table "$scratch/new.json"
}

{
  write_report
  write_patched_report
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
if ((! compare)) && jq -e 'any(.[]; .severity == "High" or .severity == "Critical")' "$scratch/new.json" >/dev/null; then
  echo 'Review the high or critical vulnerability findings.' >&2
  exit 1
fi
