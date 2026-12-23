# Packages nuStdenv builds, and builds that it refuses.
let
  pkgs = import ../.. { };
  inherit (pkgs) nuStdenv;

  # A program compiled and installed by the package's own phases.
  hello =
    args:
    nuStdenv.mkDerivation (
      {
        pname = "hello-nu";
        version = "1.0";
        src = ./hello-nu;
        buildPhase = ''
          ^$env.build.toolchain.cc hello.c -o hello.exe
        '';
        installPhase = ''
          mkdir ($env.out)/bin
          cp hello.exe ($env.out)/bin
        '';
      }
      // args
    );

  # A package without a source, whose install is code.
  only =
    name: args:
    nuStdenv.mkDerivation (
      {
        inherit name;
        dontUnpack = true;
        dontBuild = true;
        installPhase = "mkdir ($env.out)/done";
      }
      // args
    );

  # A makefile's package.
  make =
    name: args:
    nuStdenv.mkDerivation (
      {
        inherit name;
        src = ./make;
        installPhase.flags = [ "prefix=$(out)" ];
      }
      // args
    );

  # greet.dll with its header and import library, which the packages below use.
  greetDll = nuStdenv.mkDerivation {
    name = "greet-dll";
    src = ./greet-dll;
    buildPhase = ''
      ^$env.build.toolchain.cc -shared greet.c -o greet.dll -Wl,--out-implib,libgreet.dll.a
    '';
    installPhase = ''
      for dir in [bin include lib] { mkdir ($env.out)/($dir) }
      cp greet.dll ($env.out)/bin
      cp greet.h ($env.out)/include
      cp libgreet.dll.a ($env.out)/lib
    '';
  };
  greetDllInputs = only "greet-dll-inputs" {
    propagatedBuildInputs = [ greetDll ];
  };

  # A program that imports greet.dll, linked against the package it is given
  # by path, so that its inputs need not have the DLL.
  dllUser =
    args:
    nuStdenv.mkDerivation (
      {
        name = "dll-user";
        src = ./greet-dll;
        buildInputs = [ greetDllInputs ];
        library = "${greetDll}";
        buildPhase = ''
          let library = $env.build.attrs.library
          ^$env.build.toolchain.cc $"-I($library)/include" main.c $"-L($library)/lib" -lgreet -o user.exe
        '';
        installPhase = ''
          mkdir ($env.out)/bin
          cp user.exe ($env.out)/bin
        '';
      }
      // args
    );

  # An input that provides a phase, as cmake does.
  provider =
    name:
    only name {
      passthru.providesPhases.build = nuStdenv.phase "build" ''
        print "built by ${name}"
        touch built-by-${name}
      '';
    };
  tool = provider "tool";
  otherTool = provider "other-tool";
in
{
  hello = hello { };

  # greeter links libgreet, a static library that it does not name: an input
  # propagates it.
  greeter = nuStdenv.mkDerivation {
    name = "greeter-nu";
    src = ../../pkgs/by-name/gr/greeter/src;
    buildInputs = [ (only "greet-inputs" { propagatedBuildInputs = [ pkgs.libgreet ]; }) ];
    installPhase.flags = [ "prefix=$(out)" ];
  };

  # attributes changes its phases with attributes: a setting for unpack, and code
  # in place of its build phase, which would fail, given by overrideAttrs.
  attributes =
    (hello {
      buildPhase = "error make { msg: not-replaced }";
      unpackPhase.sourceRoot = "hello-nu";
    }).overrideAttrs
      {
        buildPhase = ''
          ^$env.build.toolchain.cc hello.c -o hello.exe
        '';
      };

  # What a phase defines is there in those after it: let, mut, def, the
  # environment and the working directory, through code before and after a phase
  # and an extra phase.
  sharing = only "sharing" {
    preConfigure = ''
      let version = "1.2"
      mut seen = [preConfigure]
      def shout [text: string] { $"($text)!" }
      $env.SHARED = { level: 3 }
      mkdir below
      cd below
    '';
    preBuildPhases = [
      (nuStdenv.phase "extra" ''
        $seen ++= [extra]
      '')
    ];
    installPhase = ''
      $seen ++= [install]
      let found = [$version ($seen | str join " ") (shout yes) $env.SHARED.level ($env.PWD | path basename)]
      if $found != ["1.2" "preConfigure extra install" "yes!" 3 below] {
        error make { msg: $"found ($found | to nuon)" }
      }
      mkdir ($env.out)/done
    '';
  };

  # The makefile's package, with the flags of a phase given by the package, by the
  # code before it, and both, and all the phases that are off by default.
  flags = make "flags" {
    buildPhase.flags = [ "FIRST=one" ];
    preBuild = ''
      let second = "two"
      $buildFlags ++= [$"SECOND=($second)"]
    '';
    doCheck = true;
    preInstallCheck = "$installCheckFlags ++= [$\"prefix=($env.out)\"]";
    doInstallCheck = true;
    doDist = true;
    postDist = ''
      let built = open --raw ($env.out)/built | str trim
      if $built != "one two" { error make { msg: $"built has ($built)" } }
      for file in [checked install-checked tarballs/source.tar.gz] {
        if not (($env.out)/($file) | path exists) { error make { msg: $"no ($file)" } }
      }
    '';
  };

  # The phases that are off by default are, with the code before and after them.
  skipped = make "skipped" {
    preCheck = "error make { msg: preCheck }";
    postCheck = "error make { msg: postCheck }";
    dontConfigure = true;
    configurePhase = "error make { msg: configure }";
    postInstall = ''
      if (($env.out)/checked | path exists) { error make { msg: "checked" } }
    '';
  };

  # The inputs of the tests are there for a build that runs them, and for no other.
  testInputs = only "test-inputs" {
    nativeCheckInputs = [ (hello { }) ];
    checkInputs = [ pkgs.libgreet ];
    doCheck = true;
    checkPhase = ''
      if (^hello.exe | str trim) != "Hello from nuStdenv!" { error make { msg: "no hello" } }
      if ($env.build.libraries | length) != 1 { error make { msg: "no library" } }
    '';
  };
  noTestInputs = only "no-test-inputs" {
    nativeCheckInputs = [ (hello { }) ];
    checkInputs = [ pkgs.libgreet ];
    postInstall = ''
      if (which --all hello | is-not-empty) or ($env.build.libraries | is-not-empty) {
        error make { msg: "the inputs of the tests are there" }
      }
    '';
  };

  # A phase an input provides, the same input without it, and a phase that the
  # package sets where two inputs provide it.
  provided = only "provided" {
    nativeBuildInputs = [ tool ];
    dontBuild = false;
    installPhase = "cp built-by-tool $env.out";
  };
  notProvided = make "not-provided" {
    nativeBuildInputs = [ tool ];
    dontUsePhasesOf = [ tool ];
  };
  providedTwice = only "provided-twice" {
    nativeBuildInputs = [
      tool
      otherTool
    ];
    dontBuild = false;
    buildPhase = "print mine";
  };

  # The workspace of tests/ladder/rust-checks, by nuStdenv's buildRustPackage.
  rust = nuStdenv.buildRustPackage {
    pname = "rust-checks-nu";
    version = "0.0.0";
    src = ../ladder/rust-checks;
    cargoHash = "sha256-JXOluAaCUI61wL9dGmBUZ3ej2NGl1xkXb9xPHAASc9s=";
  };

  # dllUser imports greet.dll, which its input propagates, by store path.
  # missingDll does not have the package as an input, toolDll has it as a tool,
  # twoDlls has the DLL
  # from two, and namedDll says it is one of Windows' own.
  dllUser = dllUser { };
  missingDll = dllUser { buildInputs = [ ]; };
  toolDll = dllUser {
    buildInputs = [ ];
    nativeBuildInputs = [ greetDllInputs ];
  };
  twoDlls = dllUser {
    buildInputs = [
      greetDll
      (greetDll.overrideAttrs { name = "greet-dll-again"; })
    ];
  };
  namedDll = dllUser {
    buildInputs = [ ];
    fixupPhase.systemDlls = [ "Greet.dll" ];
  };

  # Builds that fail before any phase runs, for the messages they give.
  #   badFlag        a setting the unpack phase does not declare
  #   badType        a list where the phase takes a string
  #   badFlags       a string for the flags of a phase
  #   badVariable    a misspelled variable of a phase's flags
  #   badOrder       in a list of its own, a phase before one it runs after
  #   badAttribute   an attribute for a phase the list does not hold
  #   badHook        code before a phase that is not there
  #   badSwitch      a string for doCheck
  #   badSlot        code where a list of phases goes
  #   badSettings    settings for a phase that is the package's own code
  #   badKind        an attribute that is neither code nor settings
  #   bashAttribute  an attribute of the bash stdenv
  #   twoProviders   two tools that provide one phase
  #   misplaced      a tool that provides a phase among the libraries
  #   oldInputs      a list that is not split into tools and libraries
  #   badString      $env.out as text in a string, in each place one can be
  #   unusedPatches  patches that no phase applies
  badFlag = hello { unpackPhase.sourceRoots = "hello-nu"; };
  badType = hello { unpackPhase.sourceRoot = [ "hello-nu" ]; };
  badFlags = make "bad-flags" { buildPhase.flags = "FIRST=one"; };
  badVariable = make "bad-variable" { preBuild = "$buildFlag ++= [FIRST=one]"; };
  badOrder = nuStdenv.mkDerivation {
    name = "bad-order";
    phases = with nuStdenv.phases; [
      cmakeInstall
      cmakeConfigure
      cmakeBuild
    ];
  };
  badAttribute = hello { unpakcPhase = "print hi"; };
  badHook = hello { preConfiguer = "print hi"; };
  badSwitch = hello { doCheck = "yes"; };
  badSlot = hello { preBuildPhases = "print hi"; };
  badSettings = nuStdenv.mkDerivation {
    name = "bad-settings";
    phases = [ (nuStdenv.phase "build" "print hi") ];
    buildPhase.jobs = 2;
  };
  badKind = hello { unpackPhase = true; };
  bashAttribute = hello { cmakeFlags = [ "-DFOO=ON" ]; };
  twoProviders = only "two-providers" {
    nativeBuildInputs = [
      tool
      otherTool
    ];
    dontBuild = false;
  };
  misplaced = only "misplaced" {
    buildInputs = [ tool ];
    dontBuild = false;
  };
  oldInputs = hello { inputs = [ tool ]; };
  badString = only "bad-string" {
    installPhase = ''
      mkdir "$env.out/bin"
      ^cp --target="$env.out/lib" file
      print $"$env.out/share"
      if true { ls "($env.out)/include" }
    '';
  };
  unusedPatches = hello {
    patches = [ ./hello-nu/hello.c ];
    dontPatch = true;
  };

  # Strings that hold $env. and mean it, or have the value: no fault.
  goodStrings = only "good-strings" {
    installPhase = ''
      # not "$env.out/bin"
      mkdir ($env.out)/bin $"($env.out)/lib"
      let texts = ['$env.out' r#'$env.out'# "\$env.out"]
      if ($texts | uniq | length) != 1 { error make { msg: "the texts differ" } }
      ^$env.SHELL -c 'test "$1" = "\$env.out"' sh '$env.out'
      if not ($env.out | path join bin | path exists) { error make { msg: "no bin" } }
    '';
  };

  # Builds that stop in a phase that would otherwise do nothing: a build without a
  # makefile, a check without tests, a named configure script that is not there, an
  # install that installs nothing and an unpack without a source; and a generator
  # that is neither of cmake's two.
  noMakefile = nuStdenv.mkDerivation {
    name = "no-makefile";
    src = ./hello-nu;
  };
  noTests = make "no-tests" {
    postPatch = ''
      let text = open --raw Makefile | str replace "\ncheck:" "\nother:" | str replace "PHONY: check" "PHONY:"
      $text | save --force Makefile
    '';
    doCheck = true;
  };
  noScript = make "no-script" { configurePhase.script = "./configure-other"; };
  nothingInstalled = hello { installPhase = "print nothing"; };
  noSource = nuStdenv.mkDerivation { name = "no-source"; };
  badGenerator = nuStdenv.mkDerivation {
    name = "bad-generator";
    src = ./hello-nu;
    configurePhase = nuStdenv.phases.cmakeConfigure { generator = "Nmake"; };
  };
}
