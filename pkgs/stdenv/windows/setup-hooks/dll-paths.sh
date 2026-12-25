# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: the fixup of each output writes into every PE file the
# absolute store path of each DLL it imports, the PE counterpart of an ELF
# RUNPATH.  The stdenv links every program and DLL with
# --enable-dllpath-section (../wrap-cc.sh), so each imported DLL name has
# a slot with room for a path; dllpath (pkgs/by-name/dl/dllpath) lists the
# slots and writes them.  Windows then loads each DLL from its store path
# and from nowhere else, from any directory and through a profile link, and
# the path in the file makes the DLL's package part of the output's
# references.
#
# Each PE file of the output, found by its signature and not by its name, is
# read with dllpath --list, and one dllpath refuses fails the build.  Each
# import with a slot that holds a bare name is looked up in the output
# itself, then in the bin and lib directories of each dependency the build
# runs on its host, without regard to case:
#
#   - msvcrt.dll fails the build: the stdenv links the UCRT, and a program with
#     both has two heaps and two tables of open files, so what it allocates or
#     opens with one library, the other cannot free, read or write
#   - any other DLL of Windows (isSystemDll, bundle-dlls.sh) keeps its name
#   - a DLL found once is imported by its path
#   - a DLL found nowhere, or in more than one place, fails the build,
#     naming the file, the DLL and where it was found
#
# A copy that a dependency's own fixup made is not a place its DLL is found:
# copyDll (bundle-dlls.sh) lists each one in nix-support/copied-dlls.
#
# Windows looks for the bare names a DLL imports where the program looks, and
# not beside the DLL, even when the DLL was loaded by its path.  So a DLL
# that a file imports by path must not import one that Windows does not
# provide by its bare name, and such an import fails the build.  A DLL of a
# dependency was fixed up when the dependency was built, so only one linked
# without the section has any.  The exception is a DLL in the output's bin,
# imported by a file there, since bundle-dlls.sh copies what it needs beside
# both.
#
# A file linked without the section, such as a prebuilt binary, is left to
# bundle-dlls.sh, which copies what it imports beside it.
#
# $runtimeDlls names DLLs a package loads by name with LoadLibrary, which no
# import table lists.  Each is looked up as an import is and copied into
# each directory of the output that holds a program, since LoadLibrary looks
# for a bare name beside the program and not beside the DLL that calls it.
# Its store path is written to nix-support/runtime-dlls, which keeps the
# reference.

# Whether FILE is a PE file: MZ, and PE\0\0 at the offset at 0x3c.
dllPathsIsPe() {
  local file="$1" magic offset signature

  magic=$(od -An -tx1 -N2 "$file") || return 1
  [[ ${magic//[[:space:]]/} == 4d5a ]] || return 1
  offset=$(od -An -tu4 -j60 -N4 "$file" 2> /dev/null) || return 1
  offset=${offset//[[:space:]]/}
  [[ -n $offset ]] || return 1
  signature=$(od -An -tx1 -j"$offset" -N4 "$file" 2> /dev/null) || return 1
  [[ ${signature//[[:space:]]/} == 50450000 ]]
}

# Add to inputFiles each file of INPUT's bin and lib that is not a copy its
# fixup made.
dllPathsIndexInput() {
  local input="$1" file name
  local -a copies=()
  local -A copied=()

  if [[ -f "$input/nix-support/copied-dlls" ]]; then
    mapfile -t copies < "$input/nix-support/copied-dlls"
  fi
  for file in "${copies[@]}"; do
    [[ -n $file ]] || continue
    copied["$file"]=1
  done
  for file in "$input"/bin/* "$input"/lib/*; do
    [[ -f $file ]] || continue
    [[ -z ${copied["${file#"$input"/}"]-} ]] || continue
    name=${file##*/}
    inputFiles["${name,,}"]+="$file"$'\n'
  done
}

# Set resolved to the one path of DLL NAME, which FILE imports, from
# outputFiles, else inputFiles.  Fails, saying why, for none or several.
dllPathsResolve() {
  local name="$1" file="$2" found
  local -a matches

  found=${outputFiles["${name,,}"]-}
  [[ -n $found ]] || found=${inputFiles["${name,,}"]-}
  if [[ -z $found ]]; then
    echo "fixup: $file imports $name, which is not a system DLL and is in neither the output nor a declared input" >&2
    return 1
  fi
  mapfile -t matches <<< "${found%$'\n'}"
  if ((${#matches[@]} > 1)); then
    echo "fixup: $file imports $name, which is in more than one place:" >&2
    printf 'fixup:   %s\n' "${matches[@]}" >&2
    return 1
  fi
  resolved=${matches[0]}
}

# Fail if the DLL at PATH, which FILE in directory DIR loads, imports by its
# bare name a DLL that Windows does not provide.  A slot of a DLL of the
# output is one this fixup writes.
dllPathsCheckImports() {
  local path="$1" file="$2" dir="$3" listing line kind slot current
  local -a lines

  [[ -z ${checked["$dir|$path"]-} ]] || return 0
  checked["$dir|$path"]=1
  [[ $dir != "$prefix/bin" || ${path%/*} != "$prefix/bin" ]] || return 0
  listing=$("$DLLPATH" --list "$path") || return 1

  mapfile -t lines <<< "$listing"
  for line in "${lines[@]}"; do
    IFS=$'\t' read -r kind slot _ current <<< "$line"
    [[ $kind == static || $kind == delayed ]] || continue
    [[ $path != "$prefix"/* || $slot != slot ]] || continue
    [[ $current != [A-Za-z]:[\\/]* ]] || continue
    ! isSystemDll "$current" || continue
    echo "fixup: $file imports $path, which imports $current by its bare name, so Windows looks for it beside the program and not beside ${path##*/}" >&2
    return 1
  done
}

dllPaths() {
  local file files magic name input listing line kind slot linked current resolved
  local -a outputs lines pairs
  # The files of the output and of its inputs, by lowercased name: each
  # value is the paths of that name, a line each.
  local -A outputFiles=() inputFiles=() indexed=()
  local -A checked=() written programDirs=()

  [[ -d "$prefix" ]] || return 0

  files=$(find "$prefix" -type f)
  mapfile -t outputs <<< "$files"
  for file in "${outputs[@]}"; do
    [[ -n $file ]] || continue
    name=${file##*/}
    outputFiles["${name,,}"]+="$file"$'\n'
  done
  for input in "${pkgsHostHost[@]}" "${pkgsHostTarget[@]}"; do
    [[ -z ${indexed["$input"]-} ]] || continue
    indexed["$input"]=1
    dllPathsIndexInput "$input"
  done

  # bash reads the MZ every PE file starts with, so that dllPathsIsPe starts
  # od for few files.  find does not run grep for it, since in nova-nix's
  # Windows sandbox no applet of busybox started by a link can start a
  # program.
  for file in "${outputs[@]}"; do
    [[ -n $file ]] || continue
    magic=
    IFS= read -r -N 2 magic < "$file" || true
    [[ $magic == MZ ]] || continue
    dllPathsIsPe "$file" || continue
    name=${file#"$prefix"/}
    listing=$("$DLLPATH" --list "$file") || {
      echo "fixup: dllpath cannot read $name" >&2
      exit 1
    }
    [[ ${file,,} != *.exe ]] || programDirs["${file%/*}"]=1

    # A DLL imported both at load time and delay-loaded has two lines and
    # one --replace, which fills both slots.
    pairs=()
    written=()
    mapfile -t lines <<< "$listing"
    for line in "${lines[@]}"; do
      IFS=$'\t' read -r kind slot linked current <<< "$line"
      [[ $kind == static || $kind == delayed ]] || continue
      [[ $slot == slot ]] || continue
      [[ ${linked,,} != msvcrt.dll ]] || {
        echo "fixup: $name imports msvcrt.dll, a C library beside the stdenv's, which is the UCRT" >&2
        exit 1
      }
      [[ $current != [A-Za-z]:[\\/]* ]] || continue
      ! isSystemDll "$linked" || continue
      [[ -z ${written["${linked,,}"]-} ]] || continue
      written["${linked,,}"]=1
      dllPathsResolve "$linked" "$name" || exit 1
      dllPathsCheckImports "$resolved" "$name" "${file%/*}" || exit 1
      pairs+=(--replace "$linked" "$resolved")
    done

    if ((${#pairs[@]})); then
      "$DLLPATH" "${pairs[@]}" "$file" || exit 1
      echo "fixup: $name imports ${#written[@]} DLL(s) by store path"
    fi
  done

  local dll dir
  local -a names=() references=()
  read -r -d '' -a names <<< "${runtimeDlls-}" || true
  ((${#names[@]})) || return 0
  if ((!${#programDirs[@]})); then
    echo "fixup: runtimeDlls is set, but the output holds no program to copy a DLL beside" >&2
    exit 1
  fi
  for dll in "${names[@]}"; do
    if isSystemDll "$dll"; then
      echo "fixup: runtimeDlls names $dll, a DLL of Windows, which every program finds without a copy" >&2
      exit 1
    fi
    dllPathsResolve "$dll" "runtimeDlls" || exit 1
    for dir in "${!programDirs[@]}"; do
      dllPathsCheckImports "$resolved" "runtimeDlls" "$dir" || exit 1
      [[ -e "$dir/${resolved##*/}" ]] || copyDll "$resolved" "$dir"
    done
    references+=("$resolved")
  done
  mkdir -p "$prefix/nix-support"
  printf '%s\n' "${references[@]}" > "$prefix/nix-support/runtime-dlls"
}

fixupOutputHooks+=(dllPaths)
