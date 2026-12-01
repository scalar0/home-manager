# Links from the Linux home to settings that Windows owns.
{ lib, env, ... }:
let
  # Each key is relative to the Linux home. Each value is relative to the Windows user profile.
  windowsLinks = {
    ".aws" = ".aws";
    ".azure" = ".azure";
    ".config/git" = ".config/git";
  };
  linkToWindows = local: remote: ''
    target="$windows/${remote}"
    link=${lib.escapeShellArg "${env.home}/${local}"}
    if [[ ! -e $target ]]; then
      warnEcho "Skipped ${local}. The Windows path $target does not exist."
    elif [[ ! -L $link || $(readlink "$link") != "$target" ]]; then
      # An empty directory, for example one left by an older generation, gives way to the link.
      if [[ -d $link && ! -L $link ]]; then
        run rmdir "$link" 2>/dev/null || true
      fi
      if [[ -e $link || -L $link ]]; then
        errorEcho "$link already exists. Move it, then switch again."
        exit 1
      fi
      run mkdir -p "$(dirname "$link")"
      run ln -s "$target" "$link"
    fi
  '';
in
{
  home.activation.windowsLinks = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    windows=$(/usr/bin/wslpath -u "$(/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe \
      -NoProfile -NonInteractive -Command "[Environment]::GetFolderPath('UserProfile')" | tr -d '\r')")
    ${lib.concatStrings (lib.mapAttrsToList linkToWindows windowsLinks)}
  '';
}
