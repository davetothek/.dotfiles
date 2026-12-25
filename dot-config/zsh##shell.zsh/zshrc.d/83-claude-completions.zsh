# ~/.config/zsh/zshrc.d/83-claude-completions.zsh
# SPDX-License-Identifier: MIT
# The claude CLI has no completion generator, so _claude parses the `--help`
# text at the first Tab. This keeps the options in step with the installed
# version. _gnu_generic cannot do this, because it reads option names inside a
# description (`--system-prompt[-file]`) as definitions and aborts.

# Help text for each subcommand path, kept for the life of the shell.
typeset -gA _claude_help_cache

# Parse the help of `claude <args>` into the arrays of the caller:
#   specs    option specs for _arguments
#   subcmds  name:description pairs for _describe
#   names    subcommand names and aliases
#   valued   flags that take a required value from the next word
_claude_parse_help() {
  local key="$*" line section entry term desc arg flag name rest action spec sep
  local -a entries flags excl
  local -aU choices
  specs=() subcmds=() names=() valued=()

  if (( ! ${+_claude_help_cache[$key]} )); then
    _claude_help_cache[$key]="$(command claude "$@" --help </dev/null 2>/dev/null)"
  fi

  # An entry starts at column 3. A deeper indent continues its description.
  for line in "${(@f)_claude_help_cache[$key]}"; do
    if [[ $line == [A-Z]*: ]]; then
      section=${line%:}
    elif [[ $section == (Options|Commands) ]]; then
      if [[ $line == '  '[^\ ]* ]]; then
        entries+=("$section ${line#  }")
      elif [[ $line == '   '* ]] && (( $#entries )); then
        entries[-1]+="  ${line## ##}"
      fi
    fi
  done

  for entry in "${entries[@]}"; do
    section=${entry%% *} entry=${entry#* }
    term=${entry%%  *}
    desc=${${entry#"$term"}//  ##/ }
    desc=${desc# }
    # The menu shows the first sentence only.
    line=${${desc%%. *}[1,100]}

    if [[ $section == Commands ]]; then
      for name in ${(s:|:)${term%% *}}; do
        names+=("$name")
        subcmds+=("$name:$line")
      done
      continue
    fi

    flags=(${${(s:, :)term}%% *})
    arg=''
    [[ $term == *\ [\<\[]* ]] && arg=${term#* [<\[]}

    choices=()
    if [[ $desc == *'choices: '* ]]; then
      rest=${${desc#*choices: }%%\)*}
      while [[ $rest == (#b)[^\"]#\"([^\"]#)\"(*) ]]; do
        choices+=("$match[1]") rest=$match[2]
      done
    elif [[ $desc == (#b)*\(([a-z]##(, [a-z]##)##)\)* ]]; then
      choices=(${(s:, :)match[1]})
    elif [[ $arg == model* ]]; then
      choices=(fable opus sonnet haiku)
    fi

    if (( $#choices )); then action="($choices)"
    elif [[ $arg == director* ]]; then action='_files -/'
    elif [[ $arg == *(path|file|config)* ]]; then action=_files
    else action=' '
    fi

    sep=:
    if [[ $term == *\ \[* ]]; then sep=::
    elif [[ -n $arg ]]; then valued+=($flags)
    fi

    # Escape the characters that end a description in an _arguments spec.
    line=${line//(#m)[\\\[\]:]/\\$MATCH}
    excl=("($flags)")
    [[ $arg == *...* || $desc == *repeatable* ]] && excl=('*')
    for flag in $flags; do
      spec="$excl$flag"
      if [[ -n $arg ]]; then
        [[ $flag == --* ]] && spec+='=' || spec+='+'
      fi
      spec+="[$line]"
      [[ -n $arg ]] && spec+="$sep${arg//[^a-zA-Z0-9_-]/ }:$action"
      specs+=("$spec")
    done
  done
}

_claude_subcommands() { _describe -t commands 'claude command' subcmds }

_claude() {
  local word
  local -a specs subcmds names valued subpath
  local -i i=2 start=1 positional=0

  _claude_parse_help
  while (( i < CURRENT )); do
    word=${words[i]}
    if [[ $word == -- ]]; then
      positional=1
      break
    elif [[ $word == -* ]]; then
      (( ${valued[(Ie)$word]} )) && (( i++ ))
    elif (( ${names[(Ie)$word]} )); then
      subpath+=("$word") start=i
      _claude_parse_help "${subpath[@]}"
    else
      positional=1
      break
    fi
    (( i++ ))
  done

  # Make the innermost subcommand the command word for _arguments.
  words=("${(@)words[start,-1]}")
  (( CURRENT -= start - 1 ))

  # The session commands (attach, logs, rm, stop) list no options in their help.
  # They take a session id, so file names do not apply.
  if (( ! $#specs )); then
    _message 'session id'
    return
  fi

  if (( $#subcmds && ! positional )); then
    specs+=('1:command:_claude_subcommands')
  fi
  _arguments -s -S "${specs[@]}" '*:argument:_default'
}

if (( $+commands[claude] )); then
  compdef _claude claude
fi

return 0
# vim: set ft=zsh ts=2 sw=2:
