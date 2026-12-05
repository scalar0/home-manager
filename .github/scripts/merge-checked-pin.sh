#!/usr/bin/env bash
set -euo pipefail

pr_number=${1:?Set the pull request number.}
base_branch=${2:?Set the base branch.}
head_sha=${3:?Set the pull request head SHA.}
pin_path=${4:?Set the pin file path.}

if ! gh api --paginate --slurp "repos/$GITHUB_REPOSITORY/pulls/$pr_number/files" |
  jq -e --arg path "$pin_path" '[.[][]] |
    length == 1 and .[0].filename == $path and .[0].status == "modified"' >/dev/null; then
  echo "The pull request must change only $pin_path." >&2
  exit 1
fi

branch=$(jq -rn --arg name "$base_branch" '$name | @uri')
if ! gh api --paginate --slurp "repos/$GITHUB_REPOSITORY/rules/branches/$branch" |
  jq -e 'any(.[][]; .type == "required_status_checks" and
    .parameters.strict_required_status_checks_policy == true and
    any(.parameters.required_status_checks[]; .context == "supply-chain"))' >/dev/null; then
  echo "Require the supply-chain check and an up-to-date branch in a ruleset for $base_branch." >&2
  exit 1
fi

gh api --method PUT "repos/$GITHUB_REPOSITORY/pulls/$pr_number/merge" \
  -f sha="$head_sha" -f merge_method=squash |
  jq -er 'if .merged then .message else error(.message) end'
