# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: the fixup of each output copies beside its programs and
# libraries each DLL they import by a bare name and that Windows does not
# provide: a program finds such a DLL in its own directory before the
# system's and PATH's.  dll-paths.sh, which runs first, has every file
# linked with the .dllpath section import its DLLs by their store paths, so
# what is left here is what a file linked without it, such as a prebuilt
# binary, imports.  An import that names an absolute path is where Windows
# loads the DLL from: nothing is copied for it, and it must name a file.
#
# The imports, static and delay-loaded, are read from each PE file in the
# output's bin directory with dllpath --list, which $DLLPATH names, and a
# bundled DLL's own imports in turn, to a fixpoint.  A DLL is looked for in
# $dllSearchPath, the toolchain's bin directory, then in the bin directory of
# each dependency the build runs on its host.  One found in none is an
# undeclared dependency, and fails the build.

# The DLLs of Windows that programs import, which are never bundled, matched
# without regard to case.  The list is held to what every edition of desktop
# Windows 10 and 11 has, but for Media Foundation's (evr.dll and mf*.dll),
# which an N edition has once its Media Feature Pack is added, and which no
# input can provide.  What a machine has only once other software is installed
# stays out, since a program that imports it does not start elsewhere:
# DirectX's redistributable (d3dx9_43.dll, xinput1_3.dll), Visual C++'s
# runtimes, and vulkan-1.dll, which comes with a graphics driver.  The
# api-ms-win-* and ext-ms-win-* API sets are virtual, and the system resolves
# them.
windowsSystemDlls=" \
 activeds.dll advapi32.dll authz.dll avicap32.dll avifil32.dll avrt.dll \
 bcrypt.dll bcryptprimitives.dll bluetoothapis.dll bthprops.cpl cabinet.dll \
 cfgmgr32.dll combase.dll comctl32.dll comdlg32.dll coremessaging.dll \
 credui.dll crypt32.dll cryptbase.dll cryptsp.dll cryptui.dll d2d1.dll \
 d3d10.dll d3d11.dll d3d12.dll d3d9.dll d3dcompiler_47.dll dbgeng.dll \
 dbghelp.dll dcomp.dll ddraw.dll dhcpcsvc.dll dinput.dll dinput8.dll \
 dnsapi.dll dsound.dll dwmapi.dll dwrite.dll dxgi.dll dxva2.dll esent.dll \
 evr.dll fwpuclnt.dll gdi32.dll gdi32full.dll gdiplus.dll glu32.dll hid.dll \
 httpapi.dll imagehlp.dll imm32.dll iphlpapi.dll kernel32.dll \
 kernelbase.dll ksuser.dll lz32.dll mf.dll mfplat.dll mfplay.dll \
 mfreadwrite.dll mmdevapi.dll mpr.dll msacm32.dll mscms.dll msdmo.dll \
 msftedit.dll msi.dll msimg32.dll msvcrt.dll msvfw32.dll mswsock.dll \
 ncrypt.dll netapi32.dll newdev.dll ninput.dll normaliz.dll ntdll.dll \
 odbc32.dll odbccp32.dll ole32.dll oleacc.dll oleaut32.dll oledlg.dll \
 opengl32.dll pdh.dll powrprof.dll propsys.dll psapi.dll quartz.dll \
 rasapi32.dll riched20.dll rpcrt4.dll rstrtmgr.dll schannel.dll sechost.dll \
 secur32.dll sensapi.dll setupapi.dll shcore.dll shell32.dll shfolder.dll \
 shlwapi.dll sspicli.dll t2embed.dll tapi32.dll tdh.dll traffic.dll \
 ucrtbase.dll uiautomationcore.dll urlmon.dll user32.dll userenv.dll \
 usp10.dll uxtheme.dll version.dll virtdisk.dll webservices.dll wer.dll \
 wevtapi.dll windowscodecs.dll winhttp.dll wininet.dll winmm.dll \
 winscard.dll winspool.drv wintrust.dll winusb.dll wlanapi.dll wldap32.dll \
 ws2_32.dll wsock32.dll wtsapi32.dll xaudio2_8.dll xaudio2_9.dll \
 xinput1_4.dll xinput9_1_0.dll xmllite.dll "

isSystemDll() {
  local dll="${1,,}"

  case "$dll" in
    api-ms-win-* | ext-ms-win-*) return 0 ;;
  esac
  [[ "$windowsSystemDlls" == *" $dll "* ]]
}

# Copy the DLL at PATH into DIR, a directory of the output, and list the
# copy in nix-support/copied-dlls, a path relative to the output a line, so
# that the fixup of a package that depends on this one takes the DLL from
# its own package and not from here (dll-paths.sh).
copyDll() {
  local path="$1" dir="$2" copy

  copy=$dir/${path##*/}
  cp "$path" "$copy"
  mkdir -p "$prefix/nix-support"
  printf '%s\n' "${copy#"$prefix"/}" >> "$prefix/nix-support/copied-dlls"
}

# dllpath --list prints one import a line: its kind, whether it has a slot,
# the name it was linked as and the name it holds now, separated by tabs.  A
# pattern that matches no file expands to nothing, as setup.sh sets
# nullglob.
bundleDlls() {
  local bindir="$prefix/bin"
  [[ -d "$bindir" ]] || return 0

  local -a searchDirs=("$dllSearchPath")
  local dependency binary imports kind needed dir found
  for dependency in "${pkgsHostHost[@]}" "${pkgsHostTarget[@]}"; do
    searchDirs+=("$dependency/bin")
  done

  local changed=1
  while ((changed)); do
    changed=0
    for binary in "$bindir"/*.exe "$bindir"/*.dll; do
      imports=$("$DLLPATH" --list "$binary") || {
        echo "fixup: dllpath cannot read the imports of $binary" >&2
        exit 1
      }
      while IFS=$'\t' read -r kind _ _ needed; do
        [[ $kind == static || $kind == delayed ]] || continue
        case "$needed" in
          [A-Za-z]:[\\/]*)
            [[ -e "${needed//\\//}" ]] && continue
            echo "fixup: ${binary##*/} imports $needed, which does not exist" >&2
            exit 1
            ;;
        esac
        isSystemDll "$needed" && continue
        [[ -e "$bindir/$needed" ]] && continue
        found=0
        for dir in "${searchDirs[@]}"; do
          if [[ -e "$dir/$needed" ]]; then
            copyDll "$dir/$needed" "$bindir"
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
