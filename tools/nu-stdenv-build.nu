# nova-nix build, with the errors of a nuStdenv phase placed in the Nix file the
# phase is written in.  tools/nu-stdenv-build.cmd runs it.
#
# Nushell reports an error in a phase by the phase's own file, whose path names
# the Nix file and the attribute and whose lines are the code's, as
# ".phases\pkgs\by-name\fo\foo\package.nix - postInstall.nu:3:4".  The Nix file's
# lines cannot be in the derivation, since every edit above a phase would then
# rebuild the package, so this asks the package, evaluated again, where its
# attributes are (phasePositions).  Code that is in a list of phases has no such
# position, nor has a package that no input leads to, and there this looks for the
# code in that file below the working directory.

# The phase files of a derivation, path to code, or null for a derivation nuStdenv
# did not make.
def phase-files-of [drv: string]: nothing -> any {
  let path = $drv | str replace --regex '^/nix/store/' 'C:\nix\store\'
  let shown = ^nova-nix derivation show $path | complete
  if $shown.exit_code != 0 { return null }
  $shown.stdout | from json | find-phase-files
}

# The first field named phaseFiles in a value, or in the JSON text it holds, as
# a derivation may hold its structured attributes.
def find-phase-files []: any -> any {
  let value = $in
  let kind = $value | describe --detailed | get type
  if $kind == "record" {
    if "phaseFiles" in $value { return $value.phaseFiles }
    for inner in ($value | values) {
      let found = $inner | find-phase-files
      if $found != null { return $found }
    }
  } else if $kind == "string" and ($value | str starts-with "{") {
    return (try { $value | from json | find-phase-files } catch { null })
  }
  null
}

# The positions of the code of a derivation, path to file and line, from the
# package that the arguments of nova-nix build name or one its inputs lead to.
def positions-of [drv: string, args: list<string>]: nothing -> record {
  let after = {|flags| $args | window 2 | where {|pair| $pair.0 in $flags } | get --optional 0.1 }
  let expression = do $after [--expr]
  let attribute = do $after [-A --attr]
  let paths = $args | enumerate | where {|it|
    not ($it.item | str starts-with "-") and ($it.index == 0 or ($args | get ($it.index - 1)) not-in [-A --attr --expr])
  } | get item
  let given = if $expression != null { $"\(($expression)\)" } else {
    let path = $paths | get --optional 0 | default "." | path expand | str replace --all '\' '/'
    $"\(import \"($path)\"\)"
  }
  let found = ^nova-nix eval --raw --expr $"
    let
      given = ($given);
      called = if builtins.isFunction given then given { } else given;
      inputsOf = p: builtins.concatMap \(name: let v = p.${name} or [ ]; in if builtins.isList v then v else [ ]\)
        [ "nativeBuildInputs" "buildInputs" "propagatedBuildInputs" ];
      item = p: { key = p.drvPath; package = p; };
      all = builtins.genericClosure {
        startSet = [ \(item called(if $attribute == null { "" } else { "." + $attribute })\) ];
        operator = e: map item \(builtins.filter \(i: builtins.isAttrs i && i ? drvPath\) \(inputsOf e.package\)\);
      };
      failed = builtins.filter \(e: e.key == "($drv)"\) all;
    in
    builtins.toJSON \(if failed == [ ] then { } else \(builtins.head failed\).package.phasePositions or { }\)
  " | complete
  if $found.exit_code != 0 { return {} }
  try { $found.stdout | from json } catch { {} }
}

# Where a position has a phase's code, as `places` gives it: a string's code
# begins on the line after the attribute's, or on it, and what nuStdenv wrote for
# a setting is that line's.  Nothing where the lines there are others, as below an
# antiquotation of several lines.
def place-at [position: any, code: string]: nothing -> list<record> {
  if $position == null { return [] }
  if $position.generated { return [{ file: $position.file, shift: ($position.line - 1), generated: true }] }
  let there = open --raw $position.file | lines | each { str trim }
  let wanted = $code | lines | each { str trim } | enumerate | where item != ""
  [$position.line ($position.line - 1)] | where {|shift|
    ($wanted | where {|w| ($there | get --optional ($w.index + $shift)) == $w.item } | length) * 2 > ($wanted | length)
  } | first 1 | each {|shift| { file: $position.file, shift: $shift, generated: false } }
}

# Where the Nix files named file hold a phase's code: each best match's file and
# what to add to a line of the phase for the file's line.  A line that Nix
# changed, as one with an antiquotation, matches nothing, so most lines have to
# match and not all.
def places [file: string, code: string]: nothing -> list<record> {
  let wanted = $code | lines | each { str trim } | enumerate | where item != ""
  let texts = $wanted | get item
  let matches = glob --no-dir $"**/($file)" | each {|path|
    let lines = open --raw $path | lines | each { str trim }
    let offsets = $lines | enumerate | where item in $texts | each {|found|
      $wanted | where item == $found.item | each {|w| $found.index - $w.index }
    } | flatten | uniq
    $offsets | each {|offset|
      let score = $wanted | where {|w| ($lines | get --optional ($w.index + $offset)) == $w.item } | length
      { file: $path, shift: $offset, score: $score, generated: false }
    }
  } | flatten | where {|m| $m.score * 2 > ($wanted | length) }
  if ($matches | is-empty) { return [] }
  $matches | where score == ($matches | get score | math max)
}

# Nushell's report with each place in a phase's file given as one in the Nix
# file, and the line numbers beside the code to match.
def relocate [report: list<string>, files: record, positions: record, package: string]: nothing -> list<string> {
  mut out = []
  mut inside = false
  mut shift = 0
  mut pad = ""
  for line in $report {
    let head = $line | parse --regex '^(?<before>.*,-\[).*[\\/](?<path>\.phases[\\/].*\.nu):(?<line>\d+):(?<column>\d+)\]$'
    if ($head | is-not-empty) {
      let path = $head.0.path | str replace --all '\' '/'
      let at = $head.0.line | into int
      let code = $files | get --optional ([$path] | into cell-path)
      # "package.nix - postInstall.nu", less the Nix file for code that is in none.
      let parts = $path | str replace --regex '^\.phases\/' '' | str replace --regex '\.nu$' '' | split row " - "
      let phase = $parts | last
      let nix = $parts | drop 1 | str join " - "
      let exact = if $code == null { [] } else { place-at ($positions | get --optional ([$path] | into cell-path)) $code }
      let found = if ($exact | is-not-empty) { $exact } else if $code == null or $nix == "" { [] } else { places $nix $code }
      if ($found | is-empty) {
        $inside = false
        $out = $out | append $line
        continue
      }
      let first = $found | first
      $inside = true
      $shift = $first.shift
      let row = $at + $first.shift
      # The column counts from the file's own indentation, which Nix removed.
      let indent = {|text| ($text | str length) - ($text | str trim --left | str length) }
      let there = open --raw $first.file | lines | get ($row - 1)
      let here = $code | lines | get ($at - 1)
      let column = if $first.generated { (do $indent $there) + 1 } else {
        ($head.0.column | into int) + (do $indent $there) - (do $indent $here)
      }
      $pad = "" | fill --width ([0 (($row | into string | str length) - ($at + 1 | into string | str length))] | math max)
      $out = $out | append $"($pad)($head.0.before)($first.file):($row):($column)] ($phase) of ($package)"
      for other in ($found | skip 1) {
        $out = $out | append $"($pad)    : the same code: ($other.file):($at + $other.shift)"
      }
      continue
    }
    if not $inside {
      $out = $out | append $line
      continue
    }
    let code = $line | parse --regex '^ *(?<number>\d+) \|(?<text>.*)$'
    if ($code | is-not-empty) {
      let width = ($line | str index-of "|") - 1 + ($pad | str length)
      let number = ($code.0.number | into int) + $shift | fill --alignment right --width $width
      $out = $out | append $"($number) |($code.0.text)"
    } else {
      $out = $out | append $"($pad)($line)"
      if $line =~ '^ *`----$' { $inside = false; $pad = "" }
    }
  }
  $out
}

def is-report []: string -> bool { $in =~ '^Error: nu::' }

def --wrapped main [...args: string] {
  # The log as it comes, up to an error of Nushell's: that waits for the
  # derivation, which nova-nix names after it.
  let result = ^nova-nix build ...$args o+e>| tee {
    lines | reduce --fold false {|line, held|
      let held = $held or ($line | is-report)
      if not $held { print $line }
      $held
    } | ignore
  } | complete
  let report = $result.stdout | lines | skip until {|line| $line | is-report }
  if ($report | is-not-empty) {
    let failed = $report | parse --regex "Cannot build '(?<drv>[^']+[.]drv)'"
    let files = if ($failed | is-empty) { null } else { phase-files-of $failed.0.drv }
    let shown = if $files == null { $report } else {
      let package = $failed.0.drv | parse --regex '[a-z0-9]{32}-(?<name>.*)[.]drv$' | get 0.name
      relocate $report $files (positions-of $failed.0.drv $args) $package
    }
    print ($shown | str join "\n")
  }
  exit $result.exit_code
}
