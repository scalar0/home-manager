set shell := ["bash", "-euo", "pipefail", "-c"]

artifacts := "nix/artifacts.json"

# Show the recipes.
default:
    @just --list

# Apply the configuration for the current $USER and $HOME. Home Manager adds the .pre-hm suffix to files that it replaces. Activation also upgrades Rust toolchains, cargo tools, uv and its tools, Python, pnpm global packages, Node, and rtk.
switch:
    home-manager switch -b pre-hm --impure --flake .

# Move Nixpkgs, Home Manager, and the release pins to their latest versions, then build without activation. A pin changes only when the download matches the GitHub asset digest and has a valid build attestation from its repository (needs `gh auth login`). Use `git restore flake.lock nix` to undo.
update:
    #!/usr/bin/env bash
    set -euo pipefail
    nix flake update
    # A failed command inside `for ... in $(...)` does not stop the script, so read the names first.
    names=$(jq -r 'del(."$schema") | keys[]' "{{artifacts}}")
    for name in $names; do
      repository=$(jq -r --arg n "$name" '.[$n].repository' "{{artifacts}}")
      asset=$(jq -r --arg n "$name" '.[$n].asset' "{{artifacts}}")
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
      if ! gh attestation verify "$(jq -r '.storePath' <<<"$prefetch")" --repo "$repository" >/dev/null; then
        echo "$name $tag: the build attestation check failed. The pin is unchanged." >&2
        exit 1
      fi
      jq --arg n "$name" --arg tag "$tag" --arg url "$url" --arg sha256 "$sha256" \
        '.[$n] += {tag: $tag, url: $url, sha256: $sha256}' "{{artifacts}}" >"{{artifacts}}.tmp"
      mv "{{artifacts}}.tmp" "{{artifacts}}"
    done
    nix flake check

# Upgrade everything: move the locked inputs and pins, then apply them. This replaces a manual update script.
upgrade: update switch
