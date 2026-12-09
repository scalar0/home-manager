# Nix packages. Home Manager activation installs the cargo tools, Python, and Node. See modules/rust.nix, modules/python.nix, and modules/node.nix.
# A Rust CLI tool moves here from cargo-tools.json only when Nixpkgs has its latest crates.io version.
{ pkgs, vendor }:
with pkgs;
[
  # Rustup proxies (cargo, rustc, rust-analyzer) read each project's rust-toolchain.toml.
  rustup
  # GOTOOLCHAIN=auto: go downloads the toolchain that each project's go.mod sets.
  go
  ast-grep
  cargo-llvm-cov
  cargo-mutants
  just
  mergiraf
  ripgrep
  taplo
  tokei
  typst
  wild-unwrapped # The wrapped package adds an `ld` that conflicts with the clang wrapper.
  xan
  git
  git-lfs
  gh
  _1password-cli
  nix
  jq
  shellcheck
  shfmt
  buildifier
  starpls
  # Bazelisk docs: put the binary on PATH as `bazel`.
  (runCommand "bazel" { } ''
    mkdir -p "$out/bin"
    ln -s ${bazelisk}/bin/bazelisk "$out/bin/bazel"
  '')
  vendor.aspect
  vendor.codex
  llvmPackages_latest.clang
  llvmPackages_latest.lld
  llvmPackages_latest.lldb
  graphviz
  tmux
  htop
  perl
  zstd
]
