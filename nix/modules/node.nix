# Node and the pnpm global packages. Nixpkgs provides pnpm itself. `just update` moves it.
{
  pkgs,
  lib,
  profile,
  env,
  ...
}:
let
  pnpm = "env -C ${env.home} PNPM_HOME=${env.pnpmHome} PATH=${env.pnpmHome}/bin:/usr/bin:/bin ${pkgs.pnpm}/bin/pnpm";
in
{
  home.sessionVariables.PNPM_HOME = env.pnpmHome;

  # minimumReleaseAge (minutes) keeps releases newer than the profile age out of global installs.
  # Pnpm writes ~/.config/pnpm/config.yaml itself, so this step sets the value instead of linking the file.
  # An upgrade updates the global packages. A switch installs Node only when it is missing,
  # and an upgrade moves it to the newest stable release.
  # Pnpm's "latest" alias can select a prerelease, so the Node version comes from the release index.
  home.activation.node = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pnpm} config set minimumReleaseAge ${toString (profile.minimumReleaseAgeDays * 1440)} --global
    if ${env.upgrade}; then
      run ${pnpm} update --global --latest
    fi
    if ${env.upgrade} || [[ ! -x ${env.pnpmHome}/bin/node ]]; then
      latest=$(${pkgs.curl}/bin/curl -fsSL https://nodejs.org/dist/index.json \
        | ${pkgs.jq}/bin/jq -r -f ${../latest-node.jq})
      run ${pnpm} runtime set node "$latest" --global
    fi
  '';
}
