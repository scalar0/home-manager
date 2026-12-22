{ config, wsl2 }:
rec {
  home = config.home.homeDirectory;
  localBin = "${home}/.local/bin";
  claude = "${localBin}/claude";
  codex = "${localBin}/codex";
  codexHome = "${home}/.codex";
  # The disk-backed temporary directory keeps large builds out of a tmpfs /tmp.
  tmp = if wsl2 then "${home}/.local/state/wsl-rootfs/tmp" else null;
}
