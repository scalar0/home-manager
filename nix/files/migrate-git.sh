# shellcheck shell=bash
# Run before Home Manager places any Git files. Never follow the old directory link.
(
  directory=$HOME/.config/git
  backup=$directory.pre-hm
  if [[ -L $directory ]]; then
    if [[ -z $1 || $(readlink -- "$directory") != "$1" ]]; then
      errorEcho "Unexpected Git directory link at $directory. Move the link aside before switching."
      exit 1
    fi
    if [[ -e $backup || -L $backup ]]; then
      errorEcho "Cannot back up the old Windows link. Move $backup aside before switching."
      exit 1
    fi
    run mv --update=none-fail -T -- "$directory" "$backup"
  fi
)
