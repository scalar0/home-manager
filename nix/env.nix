{ config }:
rec {
  home = config.home.homeDirectory;
  localBin = "${home}/.local/bin";
  state = "${home}/.local/state/wsl-rootfs";
  # The disk-backed temporary directory keeps large builds out of a tmpfs /tmp.
  tmp = "${state}/tmp";

  # The switch app sets HM_UPGRADE=1 when it gets --upgrade.
  upgrade = "[[ \${HM_UPGRADE-} == 1 ]]";
}
