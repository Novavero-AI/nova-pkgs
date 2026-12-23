use common.nu *
# The build phase with GNU make: runs it with the stdenv's bash as its shell, one
# job a core unless --serial.
export def phase [
  --flags: list<string> = []      # variables and options
  --targets: list<string> = []    # the makefile's default when empty
  --makefile: string              # a file make does not look for itself
  --serial                        # one job at a time
] {
  need-makefile $makefile
  let file = if $makefile == null { [] } else { [-f $makefile] }
  let jobs = if $serial { [] } else { [$"-j($env.build.cores)"] }
  let flags = $file ++ $jobs ++ [$"SHELL=($env.SHELL)"] ++ ($flags | respell) ++ $targets
  show-flags make $flags
  run-posix make ...$flags
}

# Refuses a directory without a makefile, where the phase would build nothing.
def need-makefile [makefile: any] {
  if $makefile == null and not ([GNUmakefile makefile Makefile] | any { path exists }) {
    error make --unspanned {
      msg: $"make: ($env.PWD) has no makefile"
      help: "set buildPhase and installPhase to nu code, name the makefile in buildPhase.makefile and installPhase.makefile, or skip the phases by dontBuild and dontInstall"
    }
  }
}

# The first of the targets that the makefile has, or null.
export def first-target [targets: list<string>, flags: list<string>, makefile: any]: nothing -> any {
  let file = if $makefile == null { [] } else { [-f $makefile] }
  $targets | where {|target|
    (run-posix make -n ...$file $"SHELL=($env.SHELL)" ...($flags | respell) $target | complete).exit_code == 0
  } | get --optional 0
}
