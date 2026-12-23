# The commands of nuStdenv's driver and of every phase: the build's
# environment from the package's attributes, running a phase, and the
# commands a phase works with.

# The store paths a build depends on: each input, then what each input
# propagates, as nix-support/propagated-build-inputs lists it, which the
# bash stdenv writes too, so either stdenv's packages propagate to either.
def input-closure [inputs: list<string>]: nothing -> list<string> {
  mut seen = []
  mut todo = $inputs
  while ($todo | is-not-empty) {
    let dep = $todo | first
    $todo = $todo | skip 1
    if $dep in $seen { continue }
    $seen = $seen | append $dep
    let file = $dep | path join nix-support propagated-build-inputs
    if ($file | path exists) {
      $todo = $todo | append (open --raw $file | split row --regex '\s+' | where $it != "")
    }
  }
  $seen
}

# The environment every phase runs in, from the structured attributes:
#   $env.<output>    each output's path, as $env.out
#   $env.src         the source, where the package has one
#   $env.PATH        the bin of Nushell, the stdenv's tools, nativeBuildInputs and
#                    the libraries, in this order
#   $env.CC ...      the tools by the names configure, make and cmake read: CC,
#                    CXX, LD, WINDRES, AR, RANLIB, STRIP, OBJDUMP and SHELL
#   $env.CPPFLAGS    -I for each library's include, and LDFLAGS -L for its lib
#   $env.PKG_CONFIG_PATH  each library's .pc files, where pkg-config is a tool
#   $env.build       a record: the attributes, the libraries, which are
#                    buildInputs and propagatedBuildInputs with what they
#                    propagate, their include and lib directories, the DLLs of
#                    Windows, the toolchain, the patches and the number of cores to
#                    build with, and from unpack on the source's directory
#
# The paths have forward slashes, which every Windows API takes, since
# configure, make and cmake take a backslash for an escape.
export def --env build-setup [] {
  let attrs = open $env.NIX_ATTRS_JSON_FILE
  let slashes = {|path| $path | str replace --all '\' '/' }
  for output in ($attrs.outputs | transpose name path) {
    load-env { $output.name: (do $slashes $output.path) }
  }
  if "src" in $attrs { $env.src = do $slashes $attrs.src }
  if ($attrs.patches | is-not-empty) and "patch" not-in $attrs.phaseNames {
    error make --unspanned {
      msg: "the package has patches, and no patch phase that runs to apply them"
      help: "leave out dontPatch, or list nuStdenv.phases.patch after unpack"
    }
  }

  let tools = input-closure ($attrs.baseInputs ++ $attrs.nativeBuildInputs) | each $slashes
  let libraries = input-closure ($attrs.buildInputs ++ $attrs.propagatedBuildInputs) | each $slashes
  let toolchain = $attrs.toolchain | transpose name path | update path {|it| do $slashes $it.path } | transpose --header-row --as-record
  let dirs = {|sub: string| $libraries | each {|d| $d | path join $sub } | where {|p| $p | path exists } | each $slashes }
  let bin = $tools ++ $libraries | uniq | each {|d| $d | path join bin } | where {|p| $p | path exists } | each $slashes
  $env.PATH = $bin

  # What the package propagates, for the packages that take it.
  if ($attrs.propagatedBuildInputs | is-not-empty) {
    let support = $env.out | path join nix-support
    mkdir $support
    $attrs.propagatedBuildInputs | each $slashes | str join " " | save --force ($support | path join propagated-build-inputs)
  }

  $env.build = {
    attrs: $attrs
    libraries: $libraries
    includeDirs: (do $dirs include)
    libDirs: (do $dirs lib)
    patches: ($attrs.patches | each $slashes)
    systemDlls: $attrs.systemDlls
    toolchain: $toolchain
    cores: ($env.NIX_BUILD_CORES | into int)
  }

  # The toolchain, by the names configure, make and cmake read.  The compilers,
  # the linker and windres are on PATH.
  $env.CC = "gcc"
  $env.CXX = "g++"
  $env.LD = "ld"
  $env.WINDRES = "windres"
  $env.AR = $toolchain.ar
  $env.RANLIB = $toolchain.ranlib
  $env.STRIP = $toolchain.strip
  $env.OBJDUMP = $toolchain.objdump
  $env.SHELL = $toolchain.bash
  $env.CONFIG_SHELL = $toolchain.bash
  # What a configure script cannot work out on Windows, and the bash stdenv's
  # defaults for it (pkgs/stdenv/windows/setup-hooks/configure.sh).
  $env.CONFIG_SITE = do $slashes $attrs.configSite
  $env.PATH_SEPARATOR = ";"
  $env.ac_executable_extensions = ".exe"
  # busybox's sh runs its own make unless it is told to leave it to PATH.
  $env.BB_OVERRIDE_APPLETS = "make"
  # The time and the zone a program writes into what it makes.
  $env.SOURCE_DATE_EPOCH = "315532800"
  $env.TZ = "UTC"

  $env.CPPFLAGS = $env.build.includeDirs | each {|dir| $"-I($dir)" } | str join " "
  $env.LDFLAGS = $env.build.libDirs | each {|dir| $"-L($dir)" } | str join " "
  # Where pkg-config is a tool, the libraries' .pc files: a list separated by
  # ';', and the prefix each file gives, not one worked out from its place.
  if ($tools | any {|dep| $dep | path join bin pkg-config.exe | path exists }) {
    $env.PKG_CONFIG_PATH = (do $dirs lib/pkgconfig) ++ (do $dirs share/pkgconfig) | str join ";"
    $env.PKG_CONFIG_DONT_DEFINE_PREFIX = "1"
  }
}

# Refuses a list of phases in which a phase comes before one it names in
# its `after`, or in which two phases have one name.
export def check-phase-order [phases: list<record<name: string, after: list<string>>>] {
  # The errors point at the list in the driver.
  let span = (metadata $phases).span
  let names = $phases | get name
  let twice = $names | uniq --repeated
  if ($twice | is-not-empty) {
    error make { msg: $"two phases are named ($twice | str join ', ')", label: { text: "the phases, in the order they run", span: $span } }
  }
  for entry in ($phases | enumerate) {
    for before in $entry.item.after {
      let at = $names | enumerate | where item == $before | get index
      if ($at | is-empty) {
        error make { msg: $"phase ($entry.item.name) runs after ($before), which the build does not list", label: { text: "the phases, in the order they run", span: $span } }
      }
      if ($at | first) > $entry.index {
        error make { msg: $"phase ($entry.item.name) is listed before ($before), which it runs after", label: { text: "the phases, in the order they run", span: $span } }
      }
    }
  }
}

# What to use for an attribute that nuStdenv does not have.
const RENAMED = {
  inputs: "nativeBuildInputs takes tools, as cmake, and buildInputs libraries, as zlib"
  propagatedInputs: "it is propagatedBuildInputs"
  propagatedNativeBuildInputs: "a package that needs the tool names it in its own nativeBuildInputs"
  depsBuildBuild: "nuStdenv builds for the machine it runs on, so a compiler goes in nativeBuildInputs"
  cmakeFlags: "it is configurePhase.flags"
  configureFlags: "it is configurePhase.flags"
  makeFlags: "it is buildPhase.flags, and checkPhase.flags and installPhase.flags where those take them too"
  buildFlags: "it is buildPhase.flags"
  checkFlags: "it is checkPhase.flags"
  installFlags: "it is installPhase.flags"
}

# What an attribute may be, by the kinds default.nix gives it.
const KINDS = {
  code: "nu code, as a string"
  settings: "an attribute set of the phase's settings"
  phase: "a phase"
  phases: "a list of phases, which nuStdenv.phase makes"
  bool: "true or false"
}

# Refuses an attribute that is named as one that changes the phases and changes
# none of this build's, or whose value is not of a kind it takes.
export def check-phase-attributes [
  given: list<record<name: string, kind: string>>
  phases: list<string>              # the build's, as attributes name them
  --settings: list<string> = []     # the phases that take settings
  --slots: list<string> = []        # the attributes that list phases
  --switches: list<string> = []     # and those that turn one on or off
] {
  let known = ($phases | each {|phase|
    let hook = $phase | str capitalize
    [
      { attribute: $"($phase)Phase", kinds: ([code phase] ++ (if $phase in $settings { [settings] } else { [] })) }
      { attribute: $"pre($hook)", kinds: [code] }
      { attribute: $"post($hook)", kinds: [code] }
    ]
  } | flatten) ++ ($slots | each {|name| { attribute: $name, kinds: [phases] } }) ++ (
    $switches | each {|name| { attribute: $name, kinds: [bool] } })
  let label = { text: "the attributes the package sets", span: (metadata $given).span }
  for attribute in $given {
    let other = $RENAMED | get --optional $attribute.name
    if $other != null {
      error make { msg: $"($attribute.name) is no attribute of nuStdenv", label: $label, help: $other }
    }
    let phase = $known | where attribute == $attribute.name
    if ($phase | is-empty) {
      # The nearest names first, and no more than a few.
      let near = $known | get attribute | sort-by {|name| $name | str distance $attribute.name } | first 3
      error make {
        msg: $"($attribute.name) changes no phase this build lists"
        label: $label
        help: $"the nearest that do: ($near | str join ', ')"
      }
    }
    let kinds = $phase | get kinds | flatten
    if $attribute.kind == "settings" and "code" in $kinds and "phase" in $kinds and "settings" not-in $kinds {
      error make {
        msg: $"($attribute.name) gives settings to a phase that is the package's own code and has none"
        label: $label
        help: "give it nu code, as a string"
      }
    }
    if $attribute.kind not-in $kinds {
      error make {
        msg: $"($attribute.name) is a ($attribute.kind), not ($kinds | each {|kind| $KINDS | get $kind } | str join ' or ')"
        label: $label
      }
    }
  }
}

# Refuses a phase that several tools provide.
export def refuse-providers [phase: string, tools: list<string>] {
  error make {
    msg: $"several tools provide the ($phase) phase: ($tools | str join ', ')"
    label: { text: "these", span: (metadata $tools).span }
    help: $"set ($phase)Phase, or name the ones to take without their phases in dontUsePhasesOf"
  }
}

# Refuses a tool that provides phases among the libraries, where the package would
# be built without them.
export def refuse-misplaced [tools: list<string>] {
  error make {
    msg: $"($tools | str join ', ') provides phases, and is in buildInputs or propagatedBuildInputs"
    label: { text: "these", span: (metadata $tools).span }
    help: "put it in nativeBuildInputs, or name it in dontUsePhasesOf if the package links with it"
  }
}

# Refuses a string of a package's own phases that holds $env. as text, as
# "$env.out/bin" does: Nushell puts a value into a string only in $"(...)", so
# mkdir would make a directory of that name.  Nushell's own parser finds the
# strings, so a comment is no fault, and neither is text in single quotes or a
# raw string, or a $ after a backslash, which say that the text is meant.
export def check-phase-strings [] {
  for file in ($env.build.attrs.phaseFiles | transpose path code) {
    let faults = ast --flatten $file.code | where {|token|
      let text = if $token.shape == "shape_externalarg" {
        $token.content | str replace --all --regex "'[^']*'" ""
      } else { $token.content }
      (
        $token.shape in [shape_string shape_globpattern shape_filepath shape_directory shape_external shape_externalarg shape_string_interpolation]
        and $text !~ "^['`]"
        and $text =~ '(?<!\\)\$env\.'
      )
    }
    if ($faults | is-not-empty) {
      error make {
        msg: 'a string holds $env. as text, not the value'
        src: { name: ($env.NIX_BUILD_TOP | path join $file.path | str replace --all '/' '\'), text: $file.code }
        labels: ($faults | each {|token| { text: "taken as it is written", span: $token.span } })
        help: 'write ($env.out)/bin or $"($env.out)/bin" for the value, and single quotes for the text itself'
      }
    }
  }
}

# The driver's marks around the phases, which run in the driver's own scope, for
# the log and for the name of the one that fails.
export def --env "phase begin" [name: string] {
  phase end
  print $"(ansi green_bold)phase(ansi reset) ($name)"
  $env.NU_STDENV_PHASE = { name: $name, start: (date now) }
}

export def --env "phase end" [] {
  let phase = $env.NU_STDENV_PHASE?
  if $phase != null {
    print $"(ansi green)done(ansi reset)  ($phase.name) in ((date now) - $phase.start)"
    hide-env NU_STDENV_PHASE
  }
}

export def --env "phase skip" [name: string, why: string] {
  phase end
  print $"(ansi yellow)skip(ansi reset)  ($name): ($why)"
}

# Reports the error a phase ended in and stops the build.  A program that fails
# stops Nushell without a word, so the driver catches it, and the report has the
# line that ran it.
export def "phase failed" [error: record] {
  print --stderr $error.rendered
  print --stderr $"phase ($env.NU_STDENV_PHASE?.name?) failed"
  exit 1
}

# Refuses an install that put nothing into the output.
export def check-installed [] {
  if not ($env.out | path exists) or (($env.out | path type) == dir and (ls --all $env.out | is-empty)) {
    error make --unspanned { msg: "the install phase put nothing into $out" }
  }
}

# Writes file with each key of replacements replaced by its value, and
# fails if one of the keys is not in the file, so a replacement that no
# longer matches the source stops the build.
export def substitute-in-place [file: path, replacements: record] {
  mut text = open --raw $file
  for pair in ($replacements | transpose from to) {
    if not ($text | str contains $pair.from) {
      error make { msg: $"substitute-in-place: ($file) holds no ($pair.from)" }
    }
    $text = $text | str replace --all $pair.from $pair.to
  }
  $text | save --force $file
}
