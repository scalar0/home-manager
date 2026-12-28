# shellcheck shell=bash
# Run at build time with /nix mounted. Only the generated entry points run on the host.
set -euo pipefail
: "${bundle:?}" "${out:?}"
mkdir -p "$out/bin" "$out/libexec"

# Ask the pinned loader for each program's transitive dependencies, including
# plugins loaded by Graphviz. Keep library search paths private to that program.
libraryDirs() {
  local file
  for file in "$@"; do
    "$loader" --list "$file"
  done | awk '{for (i = 1; i <= NF; i++) if ($i ~ /^\/nix\/store\//) print $i}' |
    xargs realpath -e | xargs dirname | sort -u
}

for tool in mergiraf rg fd ast-grep hyperfine xan jq rtk uv bazel aspect dot tmux htop zstd; do
  exe=$(realpath -e "$bundle/bin/$tool")
  plugins=()
  # Nixpkgs wraps these two executables with absolute exec paths. Use the
  # runtime's Git for rtk and preserve the uv wrapper's certificate setting.
  case $tool in
  uv | rtk) exe=$(realpath -e "$(dirname "$exe")/.$tool-wrapped") ;;
  dot)
    gvdir=$(dirname "$(dirname "$exe")")/lib/graphviz
    plugins=("$gvdir"/libgvplugin_*.so)
    ;;
  esac

  # Expand the store prefix and caller environment when the wrapper runs.
  # shellcheck disable=SC2016
  {
    cat <<'WRAPPER'
#!/bin/bash
set -eu
self=$(readlink -f -- "$0")
store=${self%/nix/store/*}
WRAPPER
    case $tool in
    uv) echo 'export UV_SYSTEM_CERTS=${UV_SYSTEM_CERTS-1}' ;;
    rg) echo 'export RIPGREP_CONFIG_PATH=${RIPGREP_CONFIG_PATH-"$HOME/.ripgreprc"}' ;;
    dot) printf 'export GVBINDIR="$store%s"\n' "$gvdir" ;;
    tmux) echo 'export LOCPATH=${LOCPATH:-/usr/lib/locale}' ;;
    esac
    case $tool in
    uv | dot | bazel | aspect)
      echo 'if [[ ! -w ${XDG_CACHE_HOME:-$HOME/.cache} ]]; then export XDG_CACHE_HOME="${store%/store}/runtime-cache"; fi'
      ;;
    esac

    if [[ $tool == aspect ]]; then
      # The musl launcher is static.
      printf 'exec "$store%s" "$@"\n' "$exe"
    else
      loader=$(patchelf --print-interpreter "$exe")
      dirs=$(libraryDirs "$exe" "${plugins[@]}")
      # Absolute DT_NEEDED entries (htop) ignore the loader's search path.
      # Rewrite only a private copy, never the source package.
      needed=$(patchelf --print-needed "$exe")
      while read -r lib; do
        [[ $lib == /nix/store/* ]] || continue
        if [[ $exe != "$out/libexec/$tool" ]]; then
          install -m755 "$exe" "$out/libexec/$tool"
          exe="$out/libexec/$tool"
        fi
        patchelf --replace-needed "$lib" "${lib##*/}" "$exe"
      done <<<"$needed"
      printf 'exec "$store%s" --argv0 "$0" --library-path "' "$loader"
      printf '%s\n' "$dirs" | sed 's|^|$store|' | paste -sd: | tr -d '\n'
      printf '" "$store%s" "$@"\n' "$exe"
    fi
  } >"$out/bin/$tool"
  chmod +x "$out/bin/$tool"
done

# The installer verifies the static CLI alongside the store. Follow the
# installed link so a custom HM_CLOUD_ROOT is needed only during setup.
cat >"$out/bin/nix" <<'WRAPPER'
#!/bin/bash
set -eu
self=$(readlink -f -- "$0")
root=${self%/store/nix/store/*}
# The agent can write to the workspace even when its home is read-only.
export XDG_CACHE_HOME="$root/runtime-cache"
exec "$root/nix" --extra-experimental-features 'nix-command flakes' --store "$root/store" "$@"
WRAPPER
chmod +x "$out/bin/nix"
