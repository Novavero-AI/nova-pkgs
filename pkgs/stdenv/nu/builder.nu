# The builder of every nuStdenv derivation: writes the driver, the nu script
# the package's phases make (default.nix says how), into the build
# directory and runs it with the same Nushell.  It is a script of its own,
# not the builder's code, so that Nushell parses the whole of it before any
# phase runs.
let attrs = open $env.NIX_ATTRS_JSON_FILE
let driver = $env.NIX_BUILD_TOP | path join "driver.nu"
$attrs.driver | save --force $driver
# Each phase of the package's own, in the file the driver takes it from.
for file in ($attrs.phaseFiles | transpose path code) {
  let path = $env.NIX_BUILD_TOP | path join $file.path
  mkdir ($path | path dirname)
  $file.code | save --force $path
}
cd $env.NIX_BUILD_TOP
# A configuration directory that does not exist, for this Nushell and any
# a phase starts, as default.nix gives the builder.
$env.XDG_CONFIG_HOME = 'C:\homeless-shelter'
^$nu.current-exe --no-config-file $driver
