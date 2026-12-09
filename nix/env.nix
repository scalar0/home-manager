# Values that more than one module uses. home.nix gives them to each module as the `env` argument.
# Activation starts with an empty PATH, so each activation command uses an absolute path.
{ config }:
rec {
  home = config.home.homeDirectory;
  localBin = "${home}/.local/bin";
  cloudConfigDirs = [
    ".aws"
    ".azure"
  ];
  state = "${home}/.local/state/wsl-rootfs";
  # The disk-backed temporary directory keeps large builds out of a tmpfs /tmp.
  tmp = "${state}/tmp";

  # The switch app sets HM_UPGRADE=1 when it gets --upgrade.
  upgrade = "[[ \${HM_UPGRADE-} == 1 ]]";
}
