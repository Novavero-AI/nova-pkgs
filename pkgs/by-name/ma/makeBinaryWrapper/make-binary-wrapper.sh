# shellcheck shell=bash
# makeBinaryWrapper's setup hook, whose functions make a program that starts
# another with flags and an environment of its own, as nixpkgs' of the same
# name does.  A package that takes makeBinaryWrapper as a build input has
# them, and a builder that is not the stdenv's sources this file.
#
#   makeWrapper PROGRAM WRAPPER ARGUMENT...
#     writes WRAPPER, an .exe, which runs PROGRAM.  makeBinaryWrapper is
#     the same function.
#   wrapProgram PROGRAM ARGUMENT...
#     moves PROGRAM, name.exe, to .name-wrapped.exe beside it, and makes a
#     wrapper of that in its place, which gives it the name it was called by.
#
# The arguments, which mean what they do in nixpkgs:
#
#   --argv0 NAME            the name the program is given, PROGRAM by default
#   --inherit-argv0         the name the wrapper was started by instead
#   --set VAR VALUE         sets a variable of the environment
#   --set-default VAR VALUE sets it where it is not set
#   --unset VAR             removes it
#   --prefix VAR SEP VALUE  puts VALUE and SEP before its value
#   --suffix VAR SEP VALUE  puts SEP and VALUE after it
#   --chdir DIR             the directory the program is started in
#   --add-flag ARG          an argument before those the wrapper is given
#   --add-flags ARGS        the words of ARGS, each such an argument
#   --append-flag ARG       an argument after them
#   --append-flags ARGS     the words of ARGS, each such an argument
#
# A wrapper on Linux is often a script, which the kernel starts by its #!
# line.  Windows starts no script, so a program that starts another itself,
# as cmake and ninja do, needs an .exe.  It is compiled from a few lines of C
# that hold the arguments, and launcher.h, which says what it does.
#
# The @...@ words are written in by package.nix.

# cEscaped TEXT: TEXT as it stands between the quotes of a string literal
# of C.
cEscaped() {
  local text=$1
  text=${text//\\/\\\\}
  text=${text//\"/\\\"}
  text=${text//$'\n'/\\n}
  text=${text//$'\r'/\\r}
  text=${text//$'\t'/\\t}
  # Two question marks begin a trigraph.
  text=${text//\?/\\?}
  printf '%s' "$text"
}

# cStringLiteral TEXT: TEXT as a wide string literal of C.
cStringLiteral() {
  printf 'L"%s"' "$(cEscaped "$1")"
}

# makeCWrapper PROGRAM ARGUMENT...: the C source of the wrapper.
makeCWrapper() {
  local program=$1 argv0 directory=NULL changes='' name flag option needed
  local -a before=() after=() words=()
  argv0=$(cStringLiteral "$program")
  shift
  local -a arguments=("$@")

  while (($#)); do
    option=$1
    case $option in
      --inherit-argv0) needed=0 ;;
      --argv0 | --unset | --chdir | --add-flag | --add-flags | --append-flag | --append-flags) needed=1 ;;
      --set | --set-default) needed=2 ;;
      --prefix | --suffix) needed=3 ;;
      *)
        echo "makeWrapper: unknown argument $option" >&2
        return 1
        ;;
    esac
    if (($# <= needed)); then
      echo "makeWrapper: $option takes $needed argument(s)" >&2
      return 1
    fi
    case $option in
      --set | --set-default | --unset | --prefix | --suffix)
        if [[ -z $2 || $2 == *=* ]]; then
          echo "makeWrapper: $option: '$2' is no name of a variable" >&2
          return 1
        fi
        name=$(cStringLiteral "$2")
        ;;
    esac
    case $option in
      --argv0) argv0=$(cStringLiteral "$2") ;;
      --inherit-argv0) argv0=NULL ;;
      --chdir) directory=$(cStringLiteral "$2") ;;
      --set) changes+="  { SET, $name, $(cStringLiteral "$3"), NULL },"$'\n' ;;
      --set-default) changes+="  { SET_DEFAULT, $name, $(cStringLiteral "$3"), NULL },"$'\n' ;;
      --unset) changes+="  { UNSET, $name, NULL, NULL },"$'\n' ;;
      --prefix) changes+="  { PREFIX, $name, $(cStringLiteral "$4"), $(cStringLiteral "$3") },"$'\n' ;;
      --suffix) changes+="  { SUFFIX, $name, $(cStringLiteral "$4"), $(cStringLiteral "$3") },"$'\n' ;;
      --add-flag) before+=("$2") ;;
      --append-flag) after+=("$2") ;;
      --add-flags)
        read -ra words <<< "$2"
        before+=("${words[@]}")
        ;;
      --append-flags)
        read -ra words <<< "$2"
        after+=("${words[@]}")
        ;;
    esac
    shift "$((needed + 1))"
  done

  printf '#include "launcher.h"\n\n'
  printf 'static const wchar_t *const before[] = {\n'
  for flag in "${before[@]}"; do printf '  %s,\n' "$(cStringLiteral "$flag")"; done
  printf '  NULL\n};\n\nstatic const wchar_t *const after[] = {\n'
  for flag in "${after[@]}"; do printf '  %s,\n' "$(cStringLiteral "$flag")"; done
  printf '  NULL\n};\n\nstatic const struct change changes[] = {\n%s  { SET, NULL, NULL, NULL }\n};\n\n' "$changes"
  printf 'static const struct wrapper wrapper = {\n  %s,\n  %s,\n  %s,\n  before, after, changes\n};\n\n' \
    "$(cStringLiteral "$program")" "$argv0" "$directory"
  # The program and every argument again, as plain text.  The literals above
  # are wide, so the image holds them in UTF-16, where the scan of an output
  # for the store paths it refers to, which reads bytes, finds none, and the
  # wrapper would not keep the program it starts.  used keeps the string in
  # the image though nothing reads it.
  printf 'static const char references[] __attribute__ ((used)) =\n'
  for flag in "$program" "${arguments[@]}"; do printf '  "%s\\n"\n' "$(cEscaped "$flag")"; done
  printf '  "";\n\n'
  printf 'int\nmain (void)\n{\n  return launch (&wrapper);\n}\n'
}

makeBinaryWrapper() {
  local program=$1 wrapper=$2 magic source
  shift 2

  if [[ ! -f $program ]]; then
    echo "makeWrapper: there is no program $program" >&2
    return 1
  fi
  # Windows starts what begins with MZ, a PE image, and nothing else.
  IFS= read -r -N 2 magic < "$program" || true
  if [[ $magic != MZ ]]; then
    echo "makeWrapper: $program is no program Windows can start, such as a script" >&2
    return 1
  fi
  if [[ $wrapper != *.exe ]]; then
    echo "makeWrapper: the wrapper $wrapper is not named .exe, which Windows starts programs by" >&2
    return 1
  fi

  source=$(makeCWrapper "$program" "$@") || return 1
  mkdir -p "${wrapper%/*}" || return 1

  # The compiler is the driver itself, not the stdenv's wrapper of it, which
  # this makes.  It searches no directory the environment names, and the
  # image holds no time and no symbol.
  printf '%s\n' "$source" | (
    unset CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH COMPILER_PATH LIBRARY_PATH LPATH GCC_EXEC_PREFIX
    '@cc@' -std=gnu17 -Wall -Werror -Os -s -static -Wl,--no-insert-timestamp \
      '-I@include@' -x c -o "$wrapper" -
  )
}

makeWrapper() { makeBinaryWrapper "$@"; }

wrapProgram() {
  local program=$1 directory name hidden
  shift

  if [[ ! -f $program || $program != *.exe ]]; then
    echo "wrapProgram: there is no program $program, named .exe" >&2
    return 1
  fi
  directory=.
  [[ $program == */* ]] && directory=${program%/*}
  name=${program##*/}
  hidden=$directory/.${name%.exe}-wrapped
  while [[ -e $hidden.exe ]]; do hidden+=_; done
  mv "$program" "$hidden.exe" || return 1
  makeBinaryWrapper "$hidden.exe" "$program" --inherit-argv0 "$@"
}
