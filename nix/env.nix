{ config }:
rec {
  home = config.home.homeDirectory;
  localBin = "${home}/.local/bin";
  claude = "${localBin}/claude";
  codex = "${localBin}/codex";
  codexHome = "${home}/.codex";
  state = "${home}/.local/state/wsl-rootfs";
  # The disk-backed temporary directory keeps large builds out of a tmpfs /tmp.
  tmp = "${state}/tmp";
}
