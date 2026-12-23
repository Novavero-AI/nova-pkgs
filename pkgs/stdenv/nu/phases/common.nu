# What several phases use.

# Flags for a program that takes a backslash for an escape, as configure, make
# and cmake do: each store path in them is respelled with forward slashes,
# which every Windows API takes as well.  Another backslash stays.
export def respell []: list<string> -> list<string> {
  $in | each {|flag|
    $flag | str replace --all --regex '(?:[A-Za-z]:)?[\\/]nix[\\/]store[\\/]' 'C:/nix/store/'
  }
}

# Prints a program's flags, as they are given to it.
export def show-flags [what: string, flags: list<string>] {
  print $"($what) flags: ($flags | str join ' ')"
}

# The package's name without its version.
export def package-name []: nothing -> string {
  $env.build.attrs.pname? | default $env.build.attrs.name
}

# Runs a program with the working directory spelled with forward slashes in
# PWD, which Nushell gives it with backslashes: configure refuses such a name
# as unsafe, and a makefile hands it to its shell.
export def --wrapped run-posix [...command: string] {
  ^$env.SHELL -c 'export PWD="${PWD//\\//}"; "$@"' run-posix ...$command
}
