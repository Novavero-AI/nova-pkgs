# The check phase with CMake: runs the project's tests by ctest, and fails where
# there are none.
export def phase [
  --flags: list<string> = []      # ctest's
  --path: list<string> = []       # directories of the build put on PATH, as
                                  # "." where the tests load its DLLs
] {
  let path = ($path | each {|dir| $env.PWD | path join $dir | path expand }) ++ $env.PATH
  with-env { PATH: $path } {
    ^ctest --output-on-failure --no-tests=error --parallel $env.build.cores ...$flags
  }
}
