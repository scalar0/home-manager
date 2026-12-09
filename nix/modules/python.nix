# uv tools and the default CPython.
{
  pkgs,
  lib,
  profile,
  env,
  ...
}:
let
  uv = lib.getExe pkgs.uv;
in
{
  home.sessionVariables.UV_PYTHON_PREFERENCE = "only-managed";

  home.activation = {
    uvTools = lib.hm.dag.entryAfter [ "buildTemporaryDirectory" ] ''
      if ${env.upgrade}; then
        # uv tries all tools before it reports a failure.
        run ${uv} tool upgrade --all --exclude-newer "${toString profile.minimumReleaseAgeDays} days" ||
          warnEcho "One or more uv tool upgrades failed. See the errors above."
      fi
    '';

    # Uv installs the newest stable CPython and makes it the default python.
    # A switch does this only when ~/.local/bin/python is missing. An upgrade always does it.
    python = lib.hm.dag.entryAfter [ "uvTools" ] ''
      if ${env.upgrade} || [[ ! -x ${lib.escapeShellArg "${env.localBin}/python"} ]]; then
        latest=$(${uv} python list --only-downloads --output-format json \
          | ${pkgs.jq}/bin/jq -r -f ${../latest-python.jq})
        run ${uv} python install --default --preview-features python-install-default "$latest"
      fi
    '';
  };
}
