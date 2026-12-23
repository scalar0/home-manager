{
  config,
  pkgs,
  lib,
  ...
}:
{
  programs.bash = {
    enable = true;
    enableCompletion = true;
    historyControl = [
      "ignoreboth"
      "erasedups"
    ];
    historySize = 100000;
    historyFileSize = 100000;
    shellOptions = [
      "histappend"
      "checkwinsize"
      "globstar"
    ];
    shellAliases = {
      ls = "${pkgs.coreutils}/bin/ls --color=auto";
      grep = "${pkgs.gnugrep}/bin/grep --color=auto";
      ll = "ls -alF";
      la = "ls -A";
      l = "ls -CF";
    };
    # Home Manager adds home.sessionPath to PATH only in login shells, so the loop does it in all shells.
    # The loop first removes each copy, so nested shells do not make PATH longer.
    # A direnv or nix develop environment puts the project tools first, so its shells skip the loop.
    # The $ is red when the last command failed. __git_ps1 keeps the exit status for this test.
    initExtra = ''
      if [[ -z ''${DIRENV_DIFF-}''${IN_NIX_SHELL-} ]]; then
        for entry in ${lib.escapeShellArgs (lib.reverseList config.home.sessionPath)}; do
          PATH=":$PATH:"
          while [[ $PATH == *:"$entry":* ]]; do
            PATH=''${PATH//:"$entry":/:}
          done
          PATH=''${PATH#:}
          PATH=$entry''${PATH:+:''${PATH%:}}
        done
        unset entry
        export PATH
      fi
      HISTTIMEFORMAT='%F %T '
      source ${pkgs.git}/share/bash-completion/completions/git-prompt.sh
      GIT_PS1_SHOWUNTRACKEDFILES=1
      PS1='\[\e[90m\] \u@\h \t\[\e[0m\] \[\e[1;97m\]\w\[\e[0m\]\[\e[36m\]$(__git_ps1 " (%s)")\[\e[0m\]\n\[\e[$(($? ? 31 : 0))m\]\$\[\e[0m\] '
      case "$TERM" in
        xterm* | rxvt*) PS1="\[\e]0;\u@\h: \w\a\]$PS1" ;;
      esac
    '';
  };

  home.sessionPath = [
    "${config.home.homeDirectory}/.nix-profile/bin"
    "${config.home.homeDirectory}/.local/bin"
  ];

  programs.dircolors.enable = true;
  programs.lesspipe.enable = true;
  # The file and directory lists come from ripgrep. Thus they follow ~/.ripgreprc and .gitignore,
  # and skip build directories such as target/ and node_modules/.
  programs.fzf = {
    enable = true;
    defaultCommand = "rg --files";
    fileWidget.command = "rg --files";
    # Ripgrep lists only files, so this script prints each parent directory of each file once.
    changeDirWidget.command = "${pkgs.writeShellScript "fzf-directories" ''
      ${pkgs.ripgrep}/bin/rg --files | ${pkgs.gawk}/bin/awk -F/ '{
        path = $1
        for (i = 2; i <= NF; i++) {
          if (!(path in seen)) { seen[path]; print path }
          path = path "/" $i
        }
      }'
    ''}";
  };
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
