set shell := ["bash", "-euo", "pipefail", "-c"]

artifacts := "nix/artifacts.json"

# Show the recipes.
default:
    @just --list

# Apply the configuration for the current $USER and $HOME. Home Manager adds the .pre-hm suffix to files that it replaces. Activation installs only the missing tools. With upgrade=1, activation also upgrades Rust toolchains, cargo tools, uv and its tools, Python, pnpm global packages, Node, and rtk.
switch upgrade="0":
    HM_UPGRADE={{ upgrade }} home-manager switch -b pre-hm --impure --flake .

# Check the Home Manager build, the Nix format, the Nix lint and dead-code rules, and the shell scripts. Run `nix fmt` to fix the Nix format.
check:
    nix flake check

# Move Nixpkgs, Home Manager, and the release pins to their latest versions, then build without activation. A pin changes only when the download matches the GitHub asset digest and cosign verifies a build attestation from a workflow of its repository. Use `git restore flake.lock nix` to undo.
update:
    #!/usr/bin/env bash
    set -euo pipefail
    bundle=$(mktemp)
    trap 'rm -f "$bundle"' EXIT
    nix flake update
    # A failed command inside `for ... in $(...)` does not stop the script, so read the names first.
    names=$(jq -r 'del(."$schema") | keys[]' "{{ artifacts }}")
    for name in $names; do
      repository=$(jq -r --arg n "$name" '.[$n].repository' "{{ artifacts }}")
      asset=$(jq -r --arg n "$name" '.[$n].asset' "{{ artifacts }}")
      release=$(curl -fsSL "https://api.github.com/repos/$repository/releases/latest")
      tag=$(jq -r '.tag_name' <<<"$release")
      digest=$(jq -r --arg a "$asset" '.assets[] | select(.name == $a) | .digest' <<<"$release")
      url="https://github.com/$repository/releases/download/$tag/$asset"
      prefetch=$(nix store prefetch-file --json "$url")
      sha256=$(nix hash convert --hash-algo sha256 --to base16 "$(jq -r '.hash' <<<"$prefetch")")
      if [[ $digest != "sha256:$sha256" ]]; then
        echo "$name $tag: the download sha256:$sha256 does not match the GitHub digest $digest." >&2
        exit 1
      fi
      # GitHub serves the Sigstore bundles of a public repository without a login.
      # Cosign checks a bundle against the public Sigstore trust root, the download digest,
      # and the signing workflow, which must belong to the same repository.
      if ! attestations=$(curl -fsSL "https://api.github.com/repos/$repository/attestations/sha256:$sha256"); then
        echo "$name $tag: GitHub has no build attestation for this download. The pin is unchanged." >&2
        exit 1
      fi
      verified=false
      count=$(jq '.attestations | length' <<<"$attestations")
      for ((i = 0; i < count; i++)); do
        jq --argjson i "$i" '.attestations[$i].bundle' <<<"$attestations" >"$bundle"
        if nix run --inputs-from . nixpkgs#cosign -- verify-blob-attestation --bundle "$bundle" \
          --certificate-oidc-issuer https://token.actions.githubusercontent.com \
          --certificate-identity-regexp "^https://github\.com/${repository//./\\.}/\.github/workflows/" \
          --type slsaprovenance1 "$(jq -r '.storePath' <<<"$prefetch")" >/dev/null 2>&1; then
          verified=true
          break
        fi
      done
      if [[ $verified != true ]]; then
        echo "$name $tag: cosign did not verify any of the $count build attestations. The pin is unchanged." >&2
        exit 1
      fi
      jq --arg n "$name" --arg tag "$tag" --arg url "$url" --arg sha256 "$sha256" \
        '.[$n] += {tag: $tag, url: $url, sha256: $sha256}' "{{ artifacts }}" >"{{ artifacts }}.tmp"
      mv "{{ artifacts }}.tmp" "{{ artifacts }}"
    done
    nix flake check

# Upgrade everything: move the locked inputs and pins, apply them, and upgrade the tools that activation installs. This replaces a manual update script.
upgrade: update (switch "1")
