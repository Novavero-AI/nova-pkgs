# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: the fixup of each output copies each DLL its programs and
# libraries import, and that Windows does not provide, beside them: Windows
# has no RPATH, and a program finds a DLL in its own directory before the
# system's and PATH's.  The imports are read from each PE file in the
# output's bin directory with objdump, which $OBJDUMP names, and a bundled
# DLL's own imports in turn, to a fixpoint.  A DLL is looked for in
# $dllSearchPath, the toolchain's bin directory, then in the bin directory of
# each dependency the build runs on its host.  One found in none is an
# undeclared dependency, and fails the build.

# The DLLs every Windows machine provides, which are never bundled, matched
# without regard to case.  The api-ms-win-* and ext-ms-win-* API sets are
# virtual, and the system resolves them.
windowsSystemDlls=" kernel32.dll kernelbase.dll ntdll.dll msvcrt.dll user32.dll \
 gdi32.dll gdi32full.dll advapi32.dll sechost.dll rpcrt4.dll combase.dll \
 shell32.dll shlwapi.dll ole32.dll oleaut32.dll ws2_32.dll wsock32.dll \
 comctl32.dll comdlg32.dll winmm.dll version.dll crypt32.dll secur32.dll \
 bcrypt.dll ncrypt.dll userenv.dll iphlpapi.dll dnsapi.dll setupapi.dll \
 psapi.dll powrprof.dll dbghelp.dll imm32.dll netapi32.dll mpr.dll \
 uxtheme.dll dwmapi.dll ucrtbase.dll winhttp.dll wininet.dll normaliz.dll \
 shcore.dll msimg32.dll winspool.drv bcryptprimitives.dll "

isSystemDll() {
  local dll="${1,,}"

  case "$dll" in
    api-ms-win-* | ext-ms-win-*) return 0 ;;
  esac
  [[ "$windowsSystemDlls" == *" $dll "* ]]
}

# objdump is a native program, so its text-mode output ends each line with a
# carriage return, which is removed before a name is read.  A pattern that
# matches no file expands to nothing, as setup.sh sets nullglob.
bundleDlls() {
  local bindir="$prefix/bin"
  [[ -d "$bindir" ]] || return 0

  local -a searchDirs=("$dllSearchPath")
  local dependency binary imports line needed dir found
  for dependency in "${pkgsHostHost[@]}" "${pkgsHostTarget[@]}"; do
    searchDirs+=("$dependency/bin")
  done

  local changed=1
  while ((changed)); do
    changed=0
    for binary in "$bindir"/*.exe "$bindir"/*.dll; do
      imports=$("$OBJDUMP" -p "$binary") || {
        echo "fixup: objdump failed on $binary" >&2
        exit 1
      }
      while IFS= read -r line; do
        case "$line" in
          *"DLL Name: "*) needed="${line##*"DLL Name: "}" ;;
          *) continue ;;
        esac
        needed="${needed%$'\r'}"
        # An absolute path, which ld-fixpath writes for a dependency's DLL
        # (fixpath-dll-dirs.sh), is where Windows loads the DLL from, so
        # nothing is bundled; it must name a file.
        case "$needed" in
          [A-Za-z]:[\\/]*)
            if [[ -e "$needed" ]]; then
              continue
            fi
            echo "fixup: ${binary##*/} imports $needed, which does not exist" >&2
            exit 1
            ;;
        esac
        isSystemDll "$needed" && continue
        [[ -e "$bindir/$needed" ]] && continue
        found=0
        for dir in "${searchDirs[@]}"; do
          if [[ -e "$dir/$needed" ]]; then
            cp "$dir/$needed" "$bindir/"
            echo "fixup: bundled $needed (needed by ${binary##*/})"
            changed=1
            found=1
            break
          fi
        done
        if ((!found)); then
          echo "fixup: ${binary##*/} needs $needed, which is not a system DLL and is in no declared input" >&2
          echo "fixup: searched: ${searchDirs[*]}" >&2
          exit 1
        fi
      done <<< "$imports"
    done
  done
}

fixupOutputHooks+=(bundleDlls)
