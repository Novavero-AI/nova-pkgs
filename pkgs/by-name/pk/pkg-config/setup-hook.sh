# shellcheck shell=bash
# shellcheck disable=SC2154
# pkgconf's setup hook, which a package that takes pkgconf as a build input
# sources: each dependency's lib/pkgconfig and share/pkgconfig directory goes
# on PKG_CONFIG_PATH, where pkg-config looks for a .pc file, as the hook of
# nixpkgs' pkg-config wrapper puts them.  It differs as Windows makes it:
#
#   - The directories are separated by ';', as a Windows path holds a ':'.
#   - pkgconf for Windows takes the directory above a .pc file's lib/pkgconfig
#     as its prefix, whatever prefix the file gives, since a Windows package
#     is often moved after it is installed.  A store path is never moved, so
#     the file's own prefix is read, as on any other system, and a wrong one
#     is not hidden.

addPkgConfigPath() {
  local dependency="${1//\\//}" directory

  for directory in "$dependency/lib/pkgconfig" "$dependency/share/pkgconfig"; do
    [[ -d "$directory" ]] || continue
    case ";${PKG_CONFIG_PATH-};" in
      *";$directory;"*) ;;
      *) export PKG_CONFIG_PATH="${PKG_CONFIG_PATH-}${PKG_CONFIG_PATH:+;}$directory" ;;
    esac
  done
}

export PKG_CONFIG_DONT_DEFINE_PREFIX=1

addEnvHooks "$targetOffset" addPkgConfigPath
