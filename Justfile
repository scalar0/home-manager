set shell := ["bash", "-euo", "pipefail", "-c"]

artifacts := "nix/artifacts.json"

# Show the recipes.
default:
    @just --list

# Home Manager adds the .pre-hm suffix to files that it replaces.
# Activation installs only the missing tools.
# Apply the configuration for the current $USER and $HOME. Run `just switch upgrade=1` to also upgrade installed tools.
[positional-arguments]
switch upgrade="0":
    HM_UPGRADE="${1#upgrade=}" home-manager switch -b pre-hm --impure --flake .

# Format all source files with the formatters pinned by the flake.
fmt:
    nix fmt

# Check the Home Manager build, the Nix format, the Nix lint and dead-code rules, and the shell scripts.
check:
    nix flake check

# Update the locked inputs and release pins. Check the flake without activation.
update:
    nix flake update
    just update-artifacts

# Write the release pins after the digest, signature or attestation, and flake checks pass.
update-artifacts:
    #!/usr/bin/env bash
    set -euo pipefail
    manifest=$(realpath "{{ artifacts }}")
    # Serialize pin updates in this checkout.
    exec 9<"${manifest%/*}"
    flock --exclusive 9
    # Copy the flake to the Nix store so tar can read it.
    source=$(nix flake archive --json --no-update-lock-file . | jq -er .path)
    scratch=$(mktemp -d "${manifest%/*}/.pin-update.XXXXXXXX")
    trap 'rm -rf -- "$scratch"' EXIT
    candidate="$scratch/flake"
    mkdir "$candidate"
    # Copy the flake inputs with write access. Keep the executable bits on Git hooks.
    tar -C "$source" --mode='u+w' -cf - . | tar -C "$candidate" -xf -
    updated="$candidate/{{ artifacts }}"
    bundle="$scratch/bundle"
    cosign=(nix run --inputs-from . nixpkgs#cosign --)
    issuer=https://token.actions.githubusercontent.com
    # A failed command inside `for ... in $(...)` does not stop the script, so read the names first.
    names=$(jq -r 'del(."$schema") | keys[]' "$updated")
    for name in $names; do
      repository=$(jq -r --arg n "$name" '.[$n].repository' "$updated")
      asset=$(jq -r --arg n "$name" '.[$n].asset' "$updated")
      signature_workflow=$(jq -r --arg n "$name" '.[$n].signatureWorkflow // empty' "$updated")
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
      store_path=$(jq -er '.storePath' <<<"$prefetch")
      if [[ -n $signature_workflow ]]; then
        # Verify the release signature against the workflow and tag.
        curl -fsSL --output "$bundle" "$url.sigstore"
        "${cosign[@]}" verify-blob --bundle "$bundle" --certificate-oidc-issuer "$issuer" \
          --certificate-identity "https://github.com/$repository/.github/workflows/$signature_workflow@refs/tags/$tag" \
          "$store_path"
      else
        # Verify the digest against a build attestation from this repository.
        if ! attestations=$(curl -fsSL "https://api.github.com/repos/$repository/attestations/sha256:$sha256"); then
          echo "$name $tag: GitHub has no build attestation for this download. The pin is unchanged." >&2
          exit 1
        fi
        verified=false
        count=$(jq '.attestations | length' <<<"$attestations")
        for ((i = 0; i < count; i++)); do
          jq --argjson i "$i" '.attestations[$i].bundle' <<<"$attestations" >"$bundle"
          if "${cosign[@]}" verify-blob-attestation --bundle "$bundle" \
            --certificate-oidc-issuer "$issuer" \
            --certificate-identity-regexp "^https://github\.com/${repository//./\\.}/\.github/workflows/" \
            --type slsaprovenance1 "$store_path" >/dev/null 2>&1; then
            verified=true
            break
          fi
        done
        if [[ $verified != true ]]; then
          echo "$name $tag: cosign did not verify any of the $count build attestations. The pin is unchanged." >&2
          exit 1
        fi
      fi
      jq --arg n "$name" --arg tag "$tag" --arg url "$url" --arg sha256 "$sha256" \
        '.[$n] += {tag: $tag, url: $url, sha256: $sha256}' "$updated" >"$scratch/next.json"
      mv "$scratch/next.json" "$updated"
    done
    nix flake check --no-update-lock-file "path:$candidate"
    if ! cmp -s "$manifest" "$source/{{ artifacts }}"; then
      echo "The release pins changed during the update. Run it again." >&2
      exit 1
    fi
    if ! cmp -s "$manifest" "$updated"; then
      chmod --reference="$manifest" "$updated"
      mv -- "$updated" "$manifest"
    fi

# Upgrade everything: move the locked inputs and pins, apply them, and upgrade the tools that activation installs. This replaces a manual update script.
upgrade: update (switch "1")
