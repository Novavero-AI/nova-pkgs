use common.nu *
# Copies what states the source's license to share/licenses/<pname> of the output,
# so that what a binary cache serves carries the license of the program it holds.
# That is the files and directories of the source's top directory that the bash
# stdenv's hook takes (pkgs/stdenv/windows/setup-hooks/license-files.sh): COPYING,
# LICENSE and so on, in any case and with a suffix.  A source with none installs
# none, and says so.
export def install [
  --directory: string = "."       # where they are, from the source's directory
  --extra: record = {}            # others: the name to give each, and its file
] {
  let source = $env.build.sourceRoot? | default $env.NIX_BUILD_TOP
  let directory = $source | path join $directory
  let found = ls --all $directory | get name | where {|file|
    let base = $file | path basename | str lowercase | str replace --regex '[-._0-9].*$' ''
    $base in [license licence licenses licences unlicense unlicence copying copyright notice disclaimer]
  } | each {|file| { name: ($file | path basename), file: $file } }
  let extra = $extra | transpose name file | each {|it| $it | update file { $source | path join $it.file } }
  let all = $found ++ $extra
  if ($all | is-empty) {
    print "no license file in the source"
    return
  }
  let to = $env.out | path join share licenses (package-name)
  mkdir $to
  for it in $all {
    cp --recursive $it.file ($to | path join $it.name)
    print $"license ($it.name)"
  }
}
