# Pnpm, Node, and the pnpm global packages.
{
  pkgs,
  lib,
  profile,
  env,
  vendor,
  ...
}:
let
  pnpmPackage = vendor.pnpm.overrideAttrs (old: {
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.makeWrapper ];
    postInstall = ''
      ln -s pnpm "$out/bin/pn"
      makeWrapper "$out/bin/pnpm" "$out/bin/pnpx" --add-flags dlx
      ln -s pnpx "$out/bin/pnx"
    '';
  });
  pnpm = "env -C ${env.home} PNPM_HOME=${env.pnpmHome} PATH=${env.pnpmHome}/bin:/usr/bin:/bin ${pnpmPackage}/bin/pnpm";
in
{
  home.packages = [ pnpmPackage ];
  home.sessionVariables.PNPM_HOME = env.pnpmHome;

  # minimumReleaseAge (minutes) keeps releases newer than the profile age out of global installs.
  # Pnpm writes ~/.config/pnpm/config.yaml itself, so this step sets the value instead of linking the file.
  # An upgrade updates the global packages. A switch installs Node only when it is missing,
  # and an upgrade moves it to the newest stable release.
  # Pnpm's "latest" alias can select a prerelease, so the Node version comes from the release index.
  home.activation.node = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pnpm} config set minimumReleaseAge ${toString (profile.minimumReleaseAgeDays * 1440)} --global
    if ${env.upgrade} && ! run ${pnpm} update --global --latest; then
      # Retry packages separately when the bulk update stops at a failure.
      if packages=$(${pnpm} list --global --depth 0 --json) &&
        packages=$(${pkgs.jq}/bin/jq -r '
          [.[] | ((.dependencies // {}) + (.devDependencies // {}) + (.optionalDependencies // {}))
            | select(has("pnpm") or has("@pnpm/exe") | not) | keys[]] | unique[]
        ' <<< "$packages"); then
        warnEcho "The bulk pnpm update failed. Retrying each package."
        while IFS= read -r package; do
          [[ -n $package ]] || continue
          run ${pnpm} update --global --latest -- "$package" ||
            warnEcho "Skipped the pnpm update for $package."
        done <<< "$packages"
      else
        warnEcho "Cannot list the installed pnpm packages. Skipped the remaining pnpm updates."
      fi
    fi

    installNode() {
      local releases latest
      releases=$(${pkgs.curl}/bin/curl -fsSL https://nodejs.org/dist/index.json) || return
      latest=$(${pkgs.jq}/bin/jq -er -f ${../latest-node.jq} <<< "$releases") || return
      run ${pnpm} runtime set node "$latest" --global
    }

    if [[ ! -x ${env.pnpmHome}/bin/node ]]; then
      installNode
    elif ${env.upgrade}; then
      installNode || warnEcho "Skipped the Node.js upgrade."
    fi
  '';
}
