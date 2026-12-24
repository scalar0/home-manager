# shellcheck shell=bash
# Activation scripts source this file. Home Manager supplies run, errorEcho and warnEcho.

# Make destination a symbolic link to source, and keep any data that is in its place.
ensureLink() {
  local source=$1 destination=$2 backup
  if [[ ! -f $source ]]; then
    errorEcho "Agent settings file $source does not exist."
    return 1
  fi
  if [[ -L $destination ]]; then
    if [[ $(readlink -- "$destination") == "$source" ]]; then
      return 0
    fi
    warnEcho "Replacing the link $destination, which points to $(readlink -- "$destination")."
    run rm -- "$destination"
  elif [[ -d $destination ]]; then
    if [[ -n $(ls -A -- "$destination") ]]; then
      warnEcho "Skipped the link $destination. A directory with files is in its place."
      return 0
    fi
    run rmdir -- "$destination"
  elif [[ -e $destination ]]; then
    backup="$destination.${HOME_MANAGER_BACKUP_EXT:-pre-hm}-$(date +%Y%m%d-%H%M%S)"
    run mv --update=none-fail -T -- "$destination" "$backup"
    warnEcho "Moved $destination to $backup. Its edits are not in $source."
  fi
  run mkdir -p -- "$(dirname -- "$destination")"
  run ln -sT -- "$source" "$destination"
}
