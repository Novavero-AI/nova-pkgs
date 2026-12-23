# The install phase after cargo: the programs cargo built, without their symbol
# tables, which Windows does not read.  -p keeps the zero time stamp the link
# wrote.
export def phase [] {
  let bin = $env.out | path join bin
  mkdir $bin
  let programs = glob target/release/*.exe
  if ($programs | is-empty) {
    error make --unspanned { msg: "cargo-install: cargo built no program" }
  }
  for program in $programs {
    let installed = $bin | path join ($program | path basename)
    cp $program $installed
    ^$env.build.toolchain.strip -p --strip-all $installed
  }
}
