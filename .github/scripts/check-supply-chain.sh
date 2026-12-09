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

  grype "sbom:$scratch/sbom.json" -o json >"$report"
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

write_report() {
  local limit=$1
  echo '### Vulnerability analysis'
  echo
  if ((finding_count == 0)); then
    printf 'Grype found no %s in the Home Manager runtime closure.\n' "$finding_kind"
    return
  fi

  printf 'Grype found %s in the Home Manager runtime closure (%s).\n' "$finding_kind" "$finding_count"
  if ((compare)); then
    echo 'Review the findings before you merge this pull request manually.'
  fi
  echo
  echo '```text'
  printf 'Severity\tAdvisory\tPackage\tVersion\tSource\n'
  jq -r --argjson limit "$limit" '.[:$limit][] | [.severity, .id, .package, .version, .url] | @tsv' "$scratch/new.json"
  echo '```'
  if ((finding_count > limit)); then
    echo
    printf 'This report shows the first %s findings. See the scan summary for the full list.\n' "$limit"
  fi
}

write_report "$finding_count" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
if ((! compare)) && jq -e 'any(.[]; .severity == "High" or .severity == "Critical")' "$scratch/new.json" >/dev/null; then
  echo 'Review the high or critical vulnerability findings.' >&2
  exit 1
fi
if ((compare)) && [[ -n ${GITHUB_OUTPUT:-} ]]; then
  decision=review
  if ((finding_count == 0)); then
    decision=clean
  fi
  report=$(write_report 40 | jq -Rs .)
  printf 'decision=%s\nreport=%s\n' "$decision" "$report" >>"$GITHUB_OUTPUT"
fi
