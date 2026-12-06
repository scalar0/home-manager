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
