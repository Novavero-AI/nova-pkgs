# shellcheck shell=bash
# shellcheck disable=SC2154
# The look of cargo-look.nix at a Cargo project: the cargo of its recipe's build
# phase, sourced before it.  It has cargo check the project, keeps what the build
# scripts need that ask for something, and does not fail when they do.
#
# A script asks with one of the crates in $finders, so it is one that is built from
# any of them.  Those scripts run, with the crates and features that cargo gives them
# in this project, and so do those of the project's own packages, which may say where
# its libraries are, and the scripts that either get a DEP_ variable from.  Nothing
# else is compiled, and of the C of a crate that no script is built from only the
# headers are found, but for the project's own (cargo-look-compilers.c).
#
#   asked    the names that a crate needs and the build does not have, a line
#            each: the crate, its version, the kind of the name, which is
#            pkg-config, link or program, and the name, a tab between each two
#   stopped  what the build scripts say that stop, each below the line in which
#            cargo names its crate, or what cargo says where it fails and none does
#
# A script that asks pkg-config for a library in vain may go on without it, or
# build a copy of its own.  So a crate needs what its script asks for where the
# script stops, or where it gives the linker a library that is not found.
kept=$NIX_BUILD_TOP/kept

cargo() {
  local look=$NIX_BUILD_TOP/look tab=$'\t' stops='error: failed to run custom build command for'
  local real word graph status line crate name list
  local -a options=() flags=() words
  local -A linked=()

  mkdir -p "$kept" "$look"/{asked,bin,compilers,folders,programs,units}
  touch "$look/asked/none" "$look/links"
  real=$(type -P pkg-config.exe)
  gcc "-DASKED=\"$look/asked\"" "-DREAL=\"$real\"" -o "$look/bin/pkg-config.exe" "$standIn"
  gcc "-DASKED=\"$look/asked\"" -o "$look/stand-in.exe" "$standIn"
  # Not under the name rustc.exe: Windows looks for the rustc that this one runs in
  # its own folder first.
  gcc -c -x c -o "$look/empty.o" - <<< ''
  gcc "-DUNITS=\"$look/units\"" "-DFOLDERS=\"$look/folders\"" "-DEMPTY=\"$look/empty.o\"" \
    "-DCOMPILERS=\"${CC_x86_64_pc_windows_gnu%/*}\"" -o "$look/rustc-stand-in.exe" "$compilersStandIn"
  for name in gcc g++; do
    cp "$look/rustc-stand-in.exe" "$look/compilers/$name.exe"
  done

  # cargo auditable build --release, with the project's features.
  for word in "$@"; do
    [[ $word == @(auditable|build|--release) ]] || options+=("$word")
  done
  check() {
    RUSTC_WRAPPER=$look/rustc-stand-in.exe CC_x86_64_pc_windows_gnu=$look/compilers/gcc.exe \
      CXX_x86_64_pc_windows_gnu=$look/compilers/g++.exe command cargo check --quiet "$@" "${options[@]}"
  }
  look() {
    check --keep-going --message-format json-render-diagnostics
  }

  # From here on a command that fails, or finds nothing, is an answer.
  set +e
  # cargo's graph of what it compiles and runs is an unstable option, which a
  # released cargo takes with RUSTC_BOOTSTRAP.  The id of a package says whether it is
  # one of the project's own, and named leaves that out.
  RUSTC_BOOTSTRAP=1 check --unit-graph -Z unstable-options |
    sed -e 's/{"pkg_id":/\n&/g' -e 's/"pkg_id":"path+[^"]*"/&,"own":"yes"/g' | named |
    awk -v finders="$finders" -f "$neededUnits" > "$look/needed"
  graph=$?
  while IFS= read -r name; do
    : > "$look/units/$name"
  done < "$look/needed"

  PATH=$look/bin:$PATH look > "$look/messages" 2> "$look/log"
  status=$?
  if ((graph && !status)); then
    echo "cargo-look.awk does not read cargo's graph of the project" >&2
    exit 1
  fi
  # A script may also end well, and have cargo stop with an error that it words.
  sed -n -e "s/^$stops \`\([^ ]*\) v\([^ \`]*\).*/\1$tab\2/p" \
    -e "s/^error: \([^ @]*\)@\([^ ]*\): .*/\1$tab\2/p" "$look/log" > "$look/needy"
  # The libraries that the set has and the build has not.
  tr ' ' '\n' <<< "$libraries" |
    grep -vxF -f <("$real" --list-all | cut -d ' ' -f 1) > "$look/libraries"
  # The scripts that stop run again, with a stand-in for each program that the set
  # has and the build has not.  Where each of them asked pkg-config for one of those
  # libraries, this look does without: there is a next one, which has the library,
  # and a script that then stops for a program runs again there.
  if cat "$look"/asked/* | awk -F "$tab" '
    FILENAME == ARGV[1] { library[$1]; next }
    FILENAME == ARGV[2] { again[$1, $2]; next }
    $3 ~ /pkg-config[.]exe$/ {
      for (i = 4; i <= NF; i++) {
        sub(/[ <>=].*/, "", $i)
        if ($i in library) delete again[$1, $2]
      }
    }
    END { for (script in again) some = 1; exit !some }
  ' "$look/libraries" "$look/needy" -; then
    for name in $programs; do
      type -P "$name.exe" > /dev/null || cp "$look/stand-in.exe" "$look/programs/$name.exe"
    done
    PATH=$look/bin:$PATH:$look/programs look > "$look/again" 2>&1
  fi

  # What each script gives the linker, and the folders that rustc is given.
  while IFS= read -r line; do
    crate=${line#*'"package_id":"'}
    crate=${crate%%'"'*}
    list=${line#*'"linked_paths":['}
    quoted "${list%%]*}" >> "$look/folders/scripts"
    list=${line#*'"linked_libs":['}
    # KIND:MODIFIERS=NAME:RENAME, where a library has the second name if there is
    # one.  A verbatim name is that of a file.
    while IFS= read -r name; do
      [[ $name != *+verbatim*=* ]] || continue
      name=${name#*=}
      name=${name##*:}
      [[ $name ]] || continue
      linked["-l$name"]=
      printf '%s\n' "${crate%@*}$tab${crate##*@}${tab}link$tab$name"
    done < <(quoted "${list%%]*}") >> "$look/links"
  done < <(grep -F '"reason":"build-script-executed"' "$look/messages" | named)
  while IFS= read -r name; do
    [[ $name =~ ^[a-z]+= ]] && name=${name#*=}
    [[ -z $name ]] || flags+=("-L$name")
  done < <(grep -rh . "$look/folders" | tr -s "\\\\" / | sort -u)
  echo 'int main (void) { return 0; }' > "$look/look.c"
  # shellcheck disable=SC2086
  gcc -o "$look/look.exe" "$look/look.c" "${flags[@]}" $LDFLAGS "${!linked[@]}" 2>&1 |
    sed -n 's/.*cannot find -l\([^ :]*\).*/\1/p' > "$look/unfound"

  # The crates that need something, and every name that one of them asks for.
  awk -F "$tab" 'NR == FNR { unfound[$1]; next } $4 in unfound' "$look/unfound" "$look/links" > "$look/needs"
  cut -f 1,2 "$look/needs" >> "$look/needy"
  while IFS=$tab read -r -a words; do
    name=${words[2]##*[/\\]}
    if [[ $name == pkg-config.exe ]]; then
      for word in "${words[@]:3}"; do
        [[ $word == -* ]] || printf '%s\n' "${words[0]}$tab${words[1]}${tab}pkg-config$tab${word%%[ <>=]*}"
      done
    else
      printf '%s\n' "${words[0]}$tab${words[1]}${tab}program$tab${name%.exe}"
    fi
  done < <(cat "$look"/asked/*) |
    awk -F "$tab" 'NR == FNR { needy[$1, $2]; next } ($1, $2) in needy' "$look/needy" - >> "$look/needs"
  sort -u "$look/needs" > "$kept/asked"

  # What a script writes to stdout is for cargo, but for its warnings and errors.
  # cargo names the crate of a script that ends well only in front of its errors.
  tr -d '\r' < "$look/log" | awk -v stops="$stops" '
    index($0, stops) == 1 { wanted = 1; said = 0; sub(/ \(.*\)`$/, "`"); print; stopped[$0]; next }
    match($0, /^error: [^ @]+@[^ ]+: /) {
      crate = substr($0, 8, RLENGTH - 9)
      sub(/@/, " v", crate)
      errors[stops " `" crate "`"] = errors[stops " `" crate "`"] "  " substr($0, RLENGTH + 1) "\n"
    }
    /^[^ ]/ { wanted = wanted && /^Caused by/; next }
    /^  --- std/ { said = $2; next }
    !wanted || !NF { next }
    said == "stderr" || sub(/^  cargo::?(warning|error)=/, "  ") { print }
    END { for (title in errors) if (!(title in stopped)) printf "%s\n%s", title, errors[title] }
  ' > "$kept/stopped"
  # A cargo that fails with no script that stops has not run them all, so that
  # nothing is asked for says nothing.
  if ((status)) && [[ ! -s $kept/stopped ]]; then
    {
      echo "cargo check fails with exit status $status"
      tr -d '\r' < "$look/log" | sed -n '/^error/,$p'
    } > "$kept/stopped"
  fi
  cat "$look/log"
  set -e
}

# named: the ids of crates as name@version.  An id ends so, or in the version alone
# where the folder or the repository has the crate's name.
named() {
  sed -E -e 's/("(pkg|package)_id":")[^"]*#([^"@]*@[^"]*")/\1\3/' \
    -e 's/("(pkg|package)_id":")[^"]*\/([^"\/?#]*)(\?[^"#]*)?#([^"]*")/\1\3@\5/'
}

# quoted LIST: the strings of a JSON list that holds no quote, a line each.
quoted() {
  local list=${1#'"'}
  list=${list%'"'}
  printf '%s\n' "${list//'","'/$'\n'}"
}
