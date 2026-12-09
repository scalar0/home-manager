# uv, its tools, and the default CPython.
{
  pkgs,
  lib,
  profile,
  env,
  ...
}:
let
  uv = "${env.localBin}/uv";
in
{
  home.sessionVariables.UV_PYTHON_PREFERENCE = "only-managed";

  home.activation = {
    # The official installer installs uv into ~/.local/bin when it is missing.
    # An upgrade updates uv and its tools.
    # Home Manager owns the shell files, so the installer must not change PATH.
    uv = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ ! -x ${uv} ]]; then
        run env UV_NO_MODIFY_PATH=1 ${env.installScript} sh https://astral.sh/uv/install.sh "${uv}"
      elif ${env.upgrade}; then
        run env UV_NO_MODIFY_PATH=1 PATH=${env.installerPath} ${uv} self update ||
          warnEcho "Skipped the uv upgrade."
        # uv tries all tools before it reports a failure.
        run ${uv} tool upgrade --all --exclude-newer "${toString profile.minimumReleaseAgeDays} days" ||
          warnEcho "One or more uv tool upgrades failed. See the errors above."
      fi
    '';

    # Uv installs the newest stable CPython and makes it the default python.
    # A switch does this only when ~/.local/bin/python is missing. An upgrade always does it.
    # A dry run does not install uv, so this step skips when uv is missing.
    python = lib.hm.dag.entryAfter [ "uv" ] ''
      if [[ ! -x ${uv} ]]; then
        warnEcho "Skipped Python. uv is not installed yet."
      elif ${env.upgrade} || [[ ! -x ${env.localBin}/python ]]; then
        latest=$(${uv} python list --only-downloads --output-format json \
          | ${pkgs.jq}/bin/jq -r -f ${../latest-python.jq})
        run ${uv} python install --default --preview-features python-install-default "$latest"
      fi
    '';
  };
}
