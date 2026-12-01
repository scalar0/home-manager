# Bash, the prompt, the history, and the interactive shell tools.
{
  config,
  pkgs,
  lib,
  env,
  ...
}:
{
  programs.bash = {
    enable = true;
    enableCompletion = true;
    # erasedups keeps one copy of each command, so the history holds more different commands.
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
      ls = "ls --color=auto";
      grep = "grep --color=auto";
      ll = "ls -alF";
      la = "ls -A";
      l = "ls -CF";
      sg = "ast-grep";
    };
    # Home Manager adds home.sessionPath after the inherited PATH, and only in login shells.
    # The first line puts the same list first in each interactive shell.
    # HISTTIMEFORMAT records the time of each command and shows it in `history`.
    # The prompt shows the user, host, time, directory, and Git state, then takes input on a new line.
    # Colors: gray user, host, and time, bold bright white directory, cyan Git state.
    # The $ is red when the last command failed. __git_ps1 keeps the exit status for this test.
    # Git marks: * unstaged, + staged, % untracked. The terminal title comes from the original Ubuntu shell files.
    initExtra = ''
      export PATH="${lib.concatStringsSep ":" config.home.sessionPath}:$PATH"
      HISTTIMEFORMAT='%F %T '
      source ${pkgs.git}/share/bash-completion/completions/git-prompt.sh
      GIT_PS1_SHOWDIRTYSTATE=1
      GIT_PS1_SHOWUNTRACKEDFILES=1
      PS1='\[\e[90m\] \u@\h \t\[\e[0m\] \[\e[1;97m\]\w\[\e[0m\]\[\e[36m\]$(__git_ps1 " (%s)")\[\e[0m\]\n\[\e[$(($? ? 31 : 0))m\]\$\[\e[0m\] '
      case "$TERM" in
        xterm* | rxvt*) PS1="\[\e]0;\u@\h: \w\a\]$PS1" ;;
      esac
    '';
  };

  # The one list of PATH entries, in search order.
  home.sessionPath = [
    "${env.home}/.nix-profile/bin"
    "${env.home}/.cargo/bin"
    "${env.home}/go/bin"
    env.localBin
    "${env.pnpmHome}/bin"
  ];
  home.sessionVariables.TMPDIR = env.tmp;

  # Colors for ls and less input filters, as in the original Ubuntu shell files.
  programs.dircolors.enable = true;
  programs.lesspipe.enable = true;
  # Ctrl+R searches the history, Ctrl+T inserts a file path, and Alt+C changes the directory.
  programs.fzf.enable = true;
  # Direnv loads the devShell of a project flake from its .envrc (`use flake`).
  # Nix-direnv caches the shell and keeps it safe from garbage collection.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
