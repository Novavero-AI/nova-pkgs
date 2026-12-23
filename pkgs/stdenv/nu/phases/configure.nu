use common.nu *
# The configure phase: runs an autoconf configure script with the stdenv's
# bash, for the output as its prefix.  --build names the platform, which
# configure cannot work out from busybox's uname.  A source without a script
# needs none; one the package names has to be there.
export def phase [
  --flags: list<string> = []      # the package's own, after the phase's
  --script: string
] {
  if not ($script | default "./configure" | path exists) {
    if $script != null { error make --unspanned { msg: $"configure: the source has no ($script)" } }
    print "no configure script, nothing to do"
    return
  }
  let flags = [--build=x86_64-w64-mingw32 $"--prefix=($env.out)"] ++ ($flags | respell)
  show-flags configure $flags
  run-posix $env.SHELL ($script | default "./configure") ...$flags
}
