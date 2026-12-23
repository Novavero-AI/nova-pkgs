# Compares two builds of a package, as the bash stdenv's and nuStdenv's: the files
# each installs, the text in them, and each program's and DLL's imports and
# exports.  Store hashes are left out, as the two builds have others.
#
#   nu tests/nu-stdenv/compare.nu --objdump OBJDUMP OLD NEW
#
# Prints each difference, and nothing for builds that agree.
def files [root: string]: nothing -> list<string> {
  cd $root
  glob **/* --no-dir | each { path relative-to $env.PWD | str replace --all '\' '/' } | sort
}

def plain [text: string, root: string]: nothing -> string {
  $text | str replace --all "\r" "" | str replace --all '\' '/'
  | str replace --all --regex '[0-9a-z]{32}-' '-'
}

# The names a PE file imports DLLs by, less their directories, and exports.
def interface [objdump: string, file: string]: nothing -> record<imports: list<string>, exports: list<string>> {
  let lines = ^$objdump -p $file | lines
  {
    imports: ($lines | parse --regex 'DLL Name: (?<name>.*)$' | get name | each { path basename | str lowercase } | uniq | sort)
    exports: ($lines | parse --regex '^\s+\[\s*\d+\]\s+(?:\+base\[\s*\d+\]\s+)?(?:[0-9a-f]+\s+)?(?<name>[A-Za-z_?@][^\s]*)$' | get name | uniq | sort)
  }
}

def main [--objdump: string, old: string, new: string] {
  for root in [$old $new] {
    if ($root | path type) != dir { error make --unspanned { msg: $"not a directory: '($root)'" } }
  }
  let a = files $old
  let b = files $new
  for file in ($a | where $it not-in $b) { print $"only old: ($file)" }
  for file in ($b | where $it not-in $a) { print $"only new: ($file)" }
  for file in ($a | where $it in $b) {
    let x = $old | path join $file
    let y = $new | path join $file
    if $file =~ '\.(exe|dll)$' {
      let before = interface $objdump $x
      let after = interface $objdump $y
      if $before != $after { print $"other imports or exports: ($file)" }
      let sizes = [$x $y] | each {|p| ls $p | get 0.size | into int }
      if ($sizes.0 - $sizes.1 | math abs) > 4096 { print $"other size: ($file) ($sizes.0) ($sizes.1)" }
    } else if $file !~ '\.(a|lib|mo|gmo|gz|png|bmp|ico|o)$' {
      let texts = [[$x $old] [$y $new]] | each {|p| plain (open --raw $p.0 | into binary | decode utf-8 | str trim) $p.1 }
      if $texts.0 != $texts.1 { print $"other text: ($file)" }
    }
  }
}
