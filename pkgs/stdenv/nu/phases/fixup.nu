use license-files.nu
use setup-hook.nu
use dll-paths.nu
# The fixup phase: what every output gets after the install, as the hooks of the
# bash stdenv's fixup do it: the source's license files, the setup hook, and the
# store path of each DLL in the programs that import it.  An output that is a
# file is left as it is.
export def phase [
  --license-directory: string     # where the licenses are, from the source's directory
  --extra-licenses: record = {}   # others: the name to give each, and its file
  --setup-hook: string            # the setupHook of the package
  --system-dlls: list<string> = []  # DLLs of Windows that the stdenv's list lacks
] {
  if ($env.out | path type) != dir { return }
  license-files install --directory ($license_directory | default ".") --extra $extra_licenses
  if $setup_hook != null { setup-hook install $setup_hook }
  dll-paths write --system-dlls $system_dlls
}
