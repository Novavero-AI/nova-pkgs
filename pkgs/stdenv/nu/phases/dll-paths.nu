# Writes into every program and DLL of the output the store path of each DLL it
# imports, as the bash stdenv's fixup does
# (pkgs/stdenv/windows/setup-hooks/dll-paths.sh).  Windows then loads each DLL
# from its package and from nowhere else, and the path in the file makes that
# package one the output depends on.  It runs after whatever strips the files.
#
# A DLL is looked for in the output, then in the bin and lib of the package's
# libraries (buildInputs and what they propagate), and not in its tools', without
# regard to case.  One of Windows' own keeps its bare name; --system-dlls names
# more of those.  It fails on a DLL it finds nowhere or in two places, and lists
# every one it found at fault.
export def write [--system-dlls: list<string> = []] {
  let system = $env.build.systemDlls ++ $system_dlls | str lowercase
  let own = files-in $env.out
  let provided = $env.build.libraries | each {|dep| dlls-of $dep } | flatten

  let imports = $own | where {|file| is-pe $file } | each {|file|
    imports-of $file | where {|import| not (is-settled $import $system) } | each {|import|
      { file: $file } | merge $import | merge (resolve $import $file $own $provided $system)
    }
  } | flatten

  let faults = $imports | where fault != null
  if ($faults | is-not-empty) {
    let lines = $faults | each {|it|
      $"  ($it.file | path relative-to $env.out) imports ($it.linked), ($it.fault)"
    } | uniq
    error make --unspanned {
      msg: (["dll-paths: Windows would not find these DLLs:" ...$lines] | str join "\n")
      help: "each DLL has to be in the output or in one package of buildInputs: add or remove one, or name a DLL of Windows' own in fixupPhase.systemDlls"
    }
  }

  for group in ($imports | where path != null | group-by file --to-table) {
    # A DLL imported both at load time and delay-loaded is two imports and
    # one --replace, which fills both slots.
    let pairs = $group.items | uniq-by linked
    ^$env.build.toolchain.dllpath ...($pairs | each {|it| [--replace $it.linked $it.path] } | flatten) $group.file
    print $"($group.file | path relative-to $env.out) imports ($pairs | get linked | str join ', ') by store path"
  }
}

# Where an import is found, as path, or why it is not, as fault.  Both are
# null for a DLL beside a file that has no slot, which Windows finds there.
def resolve [
  import: record<slot: string, linked: string, current: string>
  file: string
  own: list<string>
  provided: list<string>
  system: list<string>
]: nothing -> record {
  let name = $import.linked | str lowercase
  let same = {|path| ($path | path basename | str lowercase) == $name }
  if $import.slot != slot {
    # Only what a program loads by path or by name from its own directory is
    # found: Windows looks beside the program, not beside the DLL.
    let beside = $own | where {|path| (do $same $path) and ($path | path dirname) == ($file | path dirname) }
    return (if ($beside | is-not-empty) {
      { path: null, fault: null }
    } else {
      { path: null, fault: "and was linked without room for a path, so the DLL must be beside it" }
    })
  }

  let inside = $own | where $same
  let found = if ($inside | is-not-empty) { $inside } else { $provided | where $same }
  match ($found | length) {
    0 => { path: null, fault: "which is in neither the output nor a library" }
    1 => {
      let path = $found | first
      # The DLL's own imports: one of the output's is a file this phase
      # sees to, and an input's was seen to when the input was built.
      let bare = if $path in $own { [] } else {
        imports-of $path | where {|it| not (is-settled $it $system) } | get current
      }
      if ($bare | is-empty) {
        { path: $path, fault: null }
      } else {
        { path: null, fault: $"found as ($path), which imports ($bare | str join ', ') by name alone" }
      }
    }
    _ => { path: null, fault: $"which is in more than one place:($found | each {|path| $"\n    ($path)" } | str join)" }
  }
}

# Whether an import needs nothing: it names a path, or a DLL of Windows.
# The api-ms-win-* and ext-ms-win-* names are ones Windows resolves itself.
def is-settled [import: record<current: string>, system: list<string>]: nothing -> bool {
  let name = $import.current | str lowercase
  ($name =~ '^[a-z]:[\\/]') or ($name =~ '^(api|ext)-ms-win-') or ($name in $system)
}

# The DLLs a PE file imports: whether each has a slot for a path, the name it
# was linked as and the name or path it holds now.
def imports-of [file: string]: nothing -> table<slot: string, linked: string, current: string> {
  let listed = ^$env.build.toolchain.dllpath --list $file | complete
  if $listed.exit_code != 0 {
    error make --unspanned { msg: $"dll-paths: dllpath cannot read ($file): ($listed.stderr | str trim)" }
  }
  $listed.stdout
  | lines
  | split column "\t" kind slot linked current
  | where kind in [static delayed]
  | select slot linked current
}

# Whether a file is a PE file, whatever its name: MZ, and PE\0\0 at the
# offset at 0x3c.
def is-pe [file: string]: nothing -> bool {
  let header = open --raw $file | first 64 | into binary
  if ($header | length) < 64 or ($header | bytes at 0..1) != 0x[4d 5a] { return false }
  let offset = $header | bytes at 60..63 | into int --endian little
  (open --raw $file | skip $offset | first 4 | into binary) == 0x[50 45 00 00]
}

def files-in [dir: string]: nothing -> list<string> {
  if not ($dir | path exists) { return [] }
  cd $dir
  glob **/* --no-dir
}

# The DLLs an input provides, less the copies its own fixup made of others'
# (nix-support/copied-dlls), which are not the place those are found.
def dlls-of [input: string]: nothing -> list<string> {
  let root = $input | path expand
  let list = $root | path join nix-support copied-dlls
  let copied = if ($list | path exists) {
    open --raw $list | lines | each {|it| $root | path join $it | path expand }
  } else { [] }
  [bin lib]
  | each {|sub| $root | path join $sub }
  | where {|dir| $dir | path exists }
  | each {|dir| ls --all $dir | where type == file | get name }
  | flatten
  | where {|file| $file not-in $copied }
}
