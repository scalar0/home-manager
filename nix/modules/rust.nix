# The default Rust toolchain and the cargo tools.
{
  pkgs,
  lib,
  env,
  ...
}:
let
  rustupBin = "${pkgs.rustup}/bin/rustup";
  grep = "${pkgs.gnugrep}/bin/grep";
  cargoTools = lib.importJSON ../cargo-tools.json;

  # Rustup installs this default toolchain. Projects select their own with rust-toolchain.toml.
  inherit (fromTOML (builtins.readFile ../rust-toolchain.toml)) toolchain;

  # Nix supplies the compiler, pkg-config, and C libraries for crate builds.
  # The binaries link to these store paths, so a change here rebuilds every tool.
  # Cargo runs from the home directory, so a project rust-toolchain.toml in the directory
  # where the switch starts cannot select the toolchain for these builds.
  cargoPath = lib.makeBinPath (
    with pkgs;
    [
      rustup
      stdenv.cc
      gnumake
      pkg-config
      perl
      coreutils
      bash
    ]
  );
  cargoPkgConfigPath = "${pkgs.openssl.dev}/lib/pkgconfig";
  cargoFingerprint = builtins.hashString "sha256" "${cargoPath}:${cargoPkgConfigPath}";
  cargo = "${pkgs.coreutils}/bin/env -C ${env.home} PATH=${cargoPath}:/usr/bin:/bin PKG_CONFIG_PATH=${cargoPkgConfigPath} TMPDIR=${env.tmp} ${pkgs.rustup}/bin/cargo";
in
{
  # Nextest reads [profile.*] only from a project's .config/nextest.toml, not from this path.
  home.file.".config/nextest/config.toml".source = ../files/nextest/config.toml;

  home.activation = {
    # A switch installs the default toolchain when it is missing, or else adds the missing components.
    # It also makes the toolchain the default.
    # An upgrade updates the default toolchain and every other installed toolchain, for example a project nightly.
    # Nixpkgs builds rustup without self-update. `just update` moves rustup itself.
    rustToolchain = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if ${env.upgrade} || ! ${rustupBin} toolchain list | ${grep} -q '^${toolchain.channel}-'; then
        run ${rustupBin} toolchain install ${toolchain.channel} --no-self-update \
          --profile ${toolchain.profile} --component ${lib.concatStringsSep "," toolchain.components}
      else
        installed=$(${rustupBin} component list --installed --toolchain ${toolchain.channel})
        missing=()
        for component in ${lib.escapeShellArgs toolchain.components}; do
          # An installed component name can end with the target, for example clippy-x86_64-unknown-linux-gnu.
          ${grep} -Eq "^$component(-|$)" <<<"$installed" || missing+=("$component")
        done
        if (( ''${#missing[@]} )); then
          run ${rustupBin} component add --toolchain ${toolchain.channel} "''${missing[@]}"
        fi
      fi
      run ${rustupBin} default ${toolchain.channel}
      if ${env.upgrade}; then
        run ${rustupBin} update --no-self-update
      fi
    '';

    # A switch installs each missing tool. An upgrade also installs each outdated tool.
    # Cargo's own freshness check rebuilt sccache at the same version, so this step compares
    # the installed versions with the latest crates.io versions itself.
    # If crates.io does not answer, an installed tool stays as it is.
    # A change of the Nix build tools rebuilds every tool with --force.
    cargoTools = lib.hm.dag.entryAfter [ "buildTemporaryDirectory" "rustToolchain" ] ''
      if [[ $(cat ${env.state}/cargo-build-env 2>/dev/null) != ${cargoFingerprint} ]]; then
        install=(--force ${lib.escapeShellArgs cargoTools.crates})
      else
        installed=$(${cargo} install --list | ${pkgs.gnused}/bin/sed -nE 's/^([^ ]+) v([^:]+):$/\1 \2/p')
        install=()
        for crate in ${lib.escapeShellArgs cargoTools.crates}; do
          latest=""
          if ${env.upgrade}; then
            latest=$(${pkgs.curl}/bin/curl -fsS -A 'home-manager activation' "https://crates.io/api/v1/crates/$crate" \
              | ${pkgs.jq}/bin/jq -r '.crate.max_stable_version') || latest=""
          fi
          if ! ${grep} -qx "$crate ''${latest:-.*}" <<<"$installed"; then
            install+=("$crate")
          fi
        done
      fi
      if (( ''${#install[@]} )); then
        run ${cargo} install --locked "''${install[@]}"
      fi
      [[ -v DRY_RUN ]] || echo ${cargoFingerprint} >${env.state}/cargo-build-env
    '';
  };
}
