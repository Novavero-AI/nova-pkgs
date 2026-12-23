use common.nu *
# The configure phase with CMake: writes the build system into a build directory and
# goes there, where the phases after it run.  It takes the cmake of the
# package's tools, and finds each library by CMAKE_PREFIX_PATH.
#
# A package builds its tests only if it runs them, by doCheck.
export def --env phase [
  --flags: list<string> = []       # the package's own, after the phase's, so its own -D wins
  --source-dir: string = "."       # the directory of CMakeLists.txt, from the source's
  --build-dir: string = "build"
  --build-type: string = "Release"
  --generator: string              # Ninja where an input has it, or Unix Makefiles
  --doc-name: string               # share/doc's directory, the project's name by default
] {
  let source = $env.PWD | path join $source_dir | path expand
  let generator = $generator | default { if (which --all ninja | is-empty) { "Unix Makefiles" } else { "Ninja" } }
  let tool = match $generator {
    "Unix Makefiles" => "make"
    "Ninja" => "ninja"
    _ => { error make --unspanned { msg: $"configure: the generator ($generator) is neither Unix Makefiles nor Ninja" } }
  }
  let program = which --all $tool | where type == external | get --optional 0.path
  if $program == null {
    error make --unspanned { msg: $"configure: ($generator) needs ($tool), which is in no input" }
  }
  let doc = $doc_name | default { project-name ($source | path join CMakeLists.txt) }
  let include = $env.CPPFLAGS
  let out = $env.out
  mut given = [
    $"-DCMAKE_INSTALL_PREFIX=($out)"
    $"-DCMAKE_C_COMPILER=($env.CC)"
    $"-DCMAKE_CXX_COMPILER=($env.CXX)"
    $"-DCMAKE_RC_COMPILER=($env.WINDRES)"
    $"-DCMAKE_AR=($env.AR)"
    $"-DCMAKE_RANLIB=($env.RANLIB)"
    $"-DCMAKE_STRIP=($env.STRIP)"
    $"-G($generator)"
    $"-DCMAKE_MAKE_PROGRAM=($program | str replace --all '\' '/')"
    # cmake adds CFLAGS, CXXFLAGS and LDFLAGS from the environment to these,
    # and does not read CPPFLAGS.
    $"-DCMAKE_C_FLAGS_INIT=($include)"
    $"-DCMAKE_CXX_FLAGS_INIT=($include)"
    $"-DCMAKE_INSTALL_BINDIR=($out)/bin"
    $"-DCMAKE_INSTALL_SBINDIR=($out)/sbin"
    $"-DCMAKE_INSTALL_INCLUDEDIR=($out)/include"
    $"-DCMAKE_INSTALL_MANDIR=($out)/share/man"
    $"-DCMAKE_INSTALL_INFODIR=($out)/share/info"
    $"-DCMAKE_INSTALL_DOCDIR=($out)/share/doc/($doc)"
    $"-DCMAKE_INSTALL_LIBDIR=($out)/lib"
    $"-DCMAKE_INSTALL_LIBEXECDIR=($out)/libexec"
    $"-DCMAKE_INSTALL_LOCALEDIR=($out)/share/locale"
    $"-DCMAKE_BUILD_TYPE=($build_type)"
    # Neither the user's package registry nor the system's, which are in the
    # registry of the machine and not in the build's inputs.
    "-DCMAKE_EXPORT_NO_PACKAGE_REGISTRY=ON"
    "-DCMAKE_FIND_USE_PACKAGE_REGISTRY=OFF"
    "-DCMAKE_FIND_USE_SYSTEM_PACKAGE_REGISTRY=OFF"
  ]
  if "check" not-in $env.build.attrs.phaseNames {
    $given = $given | append "-DBUILD_TESTING=OFF"
  }
  let all = $given ++ ($flags | respell)
  show-flags cmake $all

  mkdir $build_dir
  cd $build_dir
  $env.CMAKE_PREFIX_PATH = $env.build.libraries | str join ";"
  ^cmake ($source | str replace --all '\' '/') ...$all
}

# The project's name, as the first project() of a CMakeLists.txt gives it, or
# the package's where that is no plain name.
def project-name [file: string]: nothing -> string {
  let found = if ($file | path exists) {
    open --raw $file | lines | parse --regex '(?i)^\s*project\s*\(\s*"?(?<name>[^\s")]*)' | get --optional 0.name
  }
  if $found != null and $found =~ '^[a-zA-Z0-9_+-]+$' { $found } else { package-name }
}
