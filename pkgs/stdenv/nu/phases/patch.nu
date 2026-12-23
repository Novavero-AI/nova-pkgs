# The patch phase: applies the package's patches in their order.  --strip is
# the number of leading directories taken off the names in them.
export def phase [--strip: int = 1] {
  for patch in $env.build.patches {
    print $"applying ($patch | path basename)"
    ^patch $"-p($strip)" -i $patch
  }
}
