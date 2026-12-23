{ pkgs }:
let
  inherit (pkgs.stdenv) hostPlatform;
  pins = pkgs.lib.importJSON ./agents.lock.json;
  target = "${hostPlatform.parsed.cpu.name}-${
    if hostPlatform.isDarwin then "apple-darwin" else "unknown-linux-musl"
  }";
  inherit (pins.codex) version;
in
{
  # Reuse the platform-specific wrapper and patching, with Anthropic's own manifest.
  claude = pkgs.claude-code.override { manifest = pins.claude; };

  # The entry point resolves sandbox, voice and code-mode resources relative to itself.
  codex =
    pkgs.runCommand "codex-${version}"
      {
        inherit version;
        meta.mainProgram = "codex";
        src = pkgs.fetchurl {
          url = "https://releases.openai.com/codex/releases/${version}/codex-package-${target}.tar.gz";
          sha256 = pins.codex.sha256.${target};
        };
        nativeBuildInputs = [ pkgs.installShellFiles ];
      }
      ''
        mkdir -p "$out" "$TMPDIR/home" "$TMPDIR/tmp"
        export HOME="$TMPDIR/home" TMPDIR="$TMPDIR/tmp"
        tar -xzf "$src" -C "$out"
        "$out/bin/codex" completion bash > codex.bash
        installShellCompletion --bash codex.bash
      '';
}
