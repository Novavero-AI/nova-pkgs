# The install phase with CMake.
export def phase [
  --flags: list<string> = []      # cmake --install's
] {
  ^cmake --install . ...$flags
}
