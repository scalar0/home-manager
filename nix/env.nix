# Values that more than one module uses. home.nix gives them to each module as the `env` argument.
# Activation starts with an empty PATH, so each activation command uses an absolute path.
{
  config,
  pkgs,
  lib,
}:
rec {
  home = config.home.homeDirectory;
  localBin = "${home}/.local/bin";
  pnpmHome = "${home}/.local/share/pnpm";
  state = "${home}/.local/state/wsl-rootfs";
  # The disk-backed temporary directory keeps large builds out of a tmpfs /tmp.
  tmp = "${state}/tmp";

  # Official install scripts need curl and the Ubuntu base tools: uname, tar, sha256sum, and others.
  # ~/.local/bin is on this PATH, so the installers do not try to add it to the shell files.
  installerPath = "${
    lib.makeBinPath (
      with pkgs;
      [
        curl
        jq
        zstd
      ]
    )
  }:${localBin}:/usr/bin:/bin";

  # A shell test for activation steps. `just upgrade` sets HM_UPGRADE=1.
  # Without it, a switch installs only the missing tools and needs no network for the others.
  upgrade = "[[ \${HM_UPGRADE-} == 1 ]]";
}
