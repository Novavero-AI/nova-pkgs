# The commands of the checks in default.nix.

def expect [what: string, got: any, wanted: any] {
  if $got != $wanted {
    error make --unspanned { msg: $"($what): got ($got | to json --raw), not ($wanted | to json --raw)" }
  }
  print $"ok ($what)"
}

def expect-true [what: string, holds: bool] { expect $what $holds true }

# Compiles a program with the flags pkg-config gives for a module.  It
# finds the DLLs of the inputs on PATH.
def link [file: string, module: string] {
  let flags = ^pkg-config --cflags --libs $module | str trim | split row --regex '\s+'
  let compiler = if ($file | str ends-with .cpp) { $env.build.toolchain.cxx } else { $env.build.toolchain.cc }
  ^$compiler $file -o program.exe ...$flags
}
