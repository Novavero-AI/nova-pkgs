# init/cmake.nix, over what its look would keep of small projects made up here:
# the answer to each, and that the look with the packages asked for is the one
# answered from.  tests/ladder/init-cmake.sh runs the look itself.
let
  runTests = import ../lib/run-tests.nix;
  inherit (builtins) concatStringsSep toJSON;

  textOf = lines: concatStringsSep "" (map (line: "${line}\n") lines);

  # A call of a project's file, as CMake's trace has it.
  call = cmd: args: {
    inherit cmd args;
    file = "CMakeLists.txt";
    line = 7;
  };

  # A target of the root project that make builds, unless attrs say otherwise.
  target = type: file: attrs: {
    inherit type;
    id = file;
    name = file;
    nameOnDisk = baseNameOf file;
    projectIndex = 0;
    artifacts = [ { path = file; } ];
  } // attrs;
  program = target "EXECUTABLE";
  dll = target "SHARED_LIBRARY";
  needs = file: { dependencies = [ { id = file; } ]; };
  links = fragment: { link.commandFragments = [ { inherit fragment; } ]; };
  inner = { projectIndex = 1; };

  noRules = "no install rule of the project's own puts a file in the package, so it holds the programs and DLLs alone, and no file that they read when they run";

  # What a look keeps of a project that CMake configures, which has these
  # calls and targets, and whose rules install these files.
  kept =
    {
      asked ? [ ],
      targets ? [ (program "app.exe" { }) ],
      installed ? [ ],
      rules ? map (_: { type = "target"; }) installed,
      innerRules ? [ ],
      ...
    }@project:
    {
      status = "0\n";
      errors = "";
      asked = textOf (map toJSON asked);
      fetched = "";
      not-found = "";
      cache = "CMAKE_PROJECT_NAME:STATIC=app\nCMAKE_PROJECT_VERSION:STATIC=1.2\n";
      unlinked = "";
      stopped = "";
      installed = textOf installed;
      built = textOf (map ({ id, ... }: id) targets);
      "codemodel.json" = toJSON {
        configurations = [
          {
            targets = map ({ id, projectIndex, ... }: { inherit projectIndex; jsonFile = id; }) targets;
            projects = [ { name = "app"; } { name = "brought"; } ];
            directories = [
              { projectIndex = 0; jsonFile = "root"; }
              { projectIndex = 1; jsonFile = "inner"; }
            ];
          }
        ];
      };
      "reply/root" = toJSON { installers = rules; };
      "reply/inner" = toJSON { installers = innerRules; };
    }
    // builtins.listToAttrs (
      map (target: { name = "reply/${target.id}"; value = toJSON target; }) targets
    )
    // removeAttrs project [ "asked" "targets" "installed" "rules" "innerRules" ];

  answerNamed =
    name: look:
    import ../../init/cmake.nix {
      project = toString ./.;
      inherit name;
      pkgs.lib = import ../../lib;
      names = {
        cmake = { ZLIB = "zlib"; SDL2 = "SDL2"; Threads = null; PkgConfig = "pkg-config"; };
        pkg-config.sdl2 = "SDL2";
        link.z = "zlib";
      };
      inherit look;
      unknown = "an argument of a later nova-nix";
    };
  answerTo = answerNamed "folder";
  # The answer to a project whose looks all keep the same.
  answer = project: answerTo (_: file: (kept project).${file});
  refusal = project: (answer project).refusal;
  stopped = errors: project: { status = "1\n"; inherit errors; } // project;
  after = errors: "the project does not build:\n\n${errors}";

  # The attributes of a recipe after its source, which every recipe has alike.
  attributesOf = found: builtins.elemAt (builtins.split "\n  };\n" found.expression) 2;
  attributes = project: attributesOf (answer project);
  tools = "  nativeBuildInputs = [ pkgs.cmake pkgs.ninja ];\n";
  copying = files: concatStringsSep "" (map (file: "    cp ${file} \"$out/bin\"\n") files);
  installPhase =
    files:
    "  installPhase = ''\n    runHook preInstall\n    mkdir -p \"$out/bin\"\n"
    + copying files
    + "    runHook postInstall\n  '';\n}\n";
  postInstall =
    files: "  postInstall = ''\n    mkdir -p \"$out/bin\"\n" + copying files + "  '';\n}\n";
in
runTests {
  "a program with no install rule is copied, from the project's folder without what is not source" = {
    expr = answer { };
    expected = {
      found = "a CMake project, app 1.2";
      notes = [ noRules ];
      expression = ''
        pkgs.stdenv.mkDerivation {
          pname = "app";
          version = "1.2";
          src = builtins.path {
            name = "source";
            path = ./.;
            # Without git's files, the link to an earlier result and any build
            # folder, which is one that holds a CMakeCache.txt.
            filter =
              path: type:
              !(builtins.elem (baseNameOf path) [ ".git" "CMakeCache.txt" ])
              && !(type == "symlink" && baseNameOf path == "result")
              && !(builtins.pathExists (path + "/CMakeCache.txt"));
          };
          nativeBuildInputs = [ pkgs.cmake pkgs.ninja ];
          installPhase = '''
            runHook preInstall
            mkdir -p "$out/bin"
            cp app.exe "$out/bin"
            runHook postInstall
          ''';
        }
      '';
    };
  };

  "the packages of what is asked for are inputs of the next look, and of the recipe" =
    let
      states = {
        "" = [ (call "find_package" [ "PkgConfig" "REQUIRED" ]) (call "FIND_PACKAGE" [ "zlib" ]) ];
        "pkg-config zlib" = [ (call "pkg_check_modules" [ "SDL" "QUIET" "sdl2>=2.0;none" ]) ];
        "SDL2 pkg-config zlib" = [ (call "find_package" [ "Threads" ]) ];
      };
    in
    {
      expr =
        (answerTo ({ inputs, ... }: file: (kept { asked = states.${toString inputs}; }).${file})).expression
        == (answer { asked = builtins.concatLists (builtins.attrValues states); }).expression;
      expected = true;
    };

  "a call that a variable leaves no argument asks for nothing" = {
    expr =
      let
        asked = [
          (call "find_package" [ "" ])
          (call "find_library" [ "Z" "NAMES" "" ])
        ];
      in
      [ (attributes { inherit asked; }) (refusal (stopped "CMake Error: no\n" { inherit asked; })) ];
    expected = [ (tools + installPhase [ "app.exe" ]) (after "CMake Error: no\n") ];
  };

  "pkg-config is a tool, and any other package a library" = {
    expr = attributes {
      asked = [
        (call "pkg_check_modules" [ "NONE" ])
        (call "pkg_search_module" [ "SDL" "sdl3" "sdl2" ])
        (call "find_library" [ "Z" "NAMES" "zlib" "z" "HINTS" "C:/z" ])
      ];
    };
    expected =
      "  nativeBuildInputs = [ pkgs.cmake pkgs.ninja pkgs.pkg-config ];\n"
      + "  buildInputs = [ pkgs.SDL2 pkgs.zlib ];\n"
      + installPhase [ "app.exe" ];
  };

  "a project for a CMake too old gets the flag that CMake names" = {
    expr = builtins.match ".*(cmakeFlags[^\n]*).*" (answerTo (
      { flags, ... }:
      file:
      (kept (
        if flags == [ ] then
          stopped "CMake Error\n  Or, add -DCMAKE_POLICY_VERSION_MINIMUM=3.5 to try\n" { }
        else
          { }
      )).${file}
    )).expression;
    expected = [ "cmakeFlags = [ \"-DCMAKE_POLICY_VERSION_MINIMUM=3.5\" ];" ];
  };

  "a library the set lacks is named where CMake stops at it, and one it does not mind is a note" = {
    expr =
      let
        asked = [
          (call "find_package" [ "Doxygen" ])
          (call "find_package" [ "SDL3" "REQUIRED" ])
          (call "find_library" [ "SDL3_LIBRARY" "sdl3" ] // { file = "FindSDL3.cmake"; })
          (call "find_library" [ "PIXMAN" "pixman-1" ])
          (call "pkg_check_modules" [ "GTK" "gtk+-3.0 >= 3.2" ])
          (call "find_library" [ "MATH" "m" ])
          (call "find_package" [ "ZLIB" "99" ])
          (call "find_program" [ "GLSLC" "NAMES" "glslc" ])
          (call "check_include_files" [ "stdio.h;zlib.h" "HAVE_Z" ])
        ];
      in
      [
        (refusal (stopped "CMake Error: no file \"SDL3Config.cmake\" provided by \"SDL3\", no SDL3_LIBRARY\n" { inherit asked; }))
        (refusal (stopped "CMake Error: PIXMAN is NOTFOUND, and I'm without 'gtk+-3.0'\n" { inherit asked; }))
        (answer {
          inherit asked;
          not-found = "Other;Doxygen;ZLIB";
          cache = "PIXMAN:FILEPATH=PIXMAN-NOTFOUND\nGTK_FOUND:INTERNAL=\nGLSLC:FILEPATH=GLSLC-NOTFOUND\nHAVE_Z:INTERNAL=\n";
        }).notes
      ];
    expected = [
      "nova-pkgs does not have what the project needs: SDL3 (CMakeLists.txt:7)\n${after "CMake Error: no file \"SDL3Config.cmake\" provided by \"SDL3\", no SDL3_LIBRARY\n"}"
      "nova-pkgs does not have what the project needs: pixman-1 (CMakeLists.txt:7), gtk+-3.0 (CMakeLists.txt:7)\n${after "CMake Error: PIXMAN is NOTFOUND, and I'm without 'gtk+-3.0'\n"}"
      [
        "CMake does not find these, and configures the project without them: Doxygen, pixman-1, gtk+-3.0, ZLIB, glslc, HAVE_Z"
        noRules
      ]
    ];
  };

  "a library of a link line that the linker does not find is a package's, or lacking" = {
    expr = [
      (attributes { targets = [ (program "app.exe" (links "a/libx.a -lz -lgdi32")) ]; unlinked = "z\n"; })
      (refusal {
        targets = [ (program "app.exe" (links "-lz -lraylib -lown")) ];
        built = "app.exe\nown/libown.a\n";
        unlinked = "z\nraylib\nown\n";
      })
    ];
    expected = [
      (tools + "  buildInputs = [ pkgs.zlib ];\n" + installPhase [ "app.exe" ])
      "nova-pkgs does not have what the project needs: raylib (linked by app.exe)"
    ];
  };

  "what a project downloads is named" = {
    expr =
      let
        external = call "ExternalProject_Add" [ "sdl" "URL" "https://example.invalid/sdl.zip" ];
        file = call "file" [ "DOWNLOAD" "https://example.invalid/CPM.cmake" "CPM.cmake" ];
      in
      [
        (refusal (
          stopped "CMake Error: no raylib\n" {
            fetched = "raylib\nraylib\n";
            asked = [
              external
              file
              (call "find_package" [ "raylib" "QUIET" ] // { file = "FetchContent.cmake"; })
            ];
          }
        ))
        (refusal {
          asked = [ external file ];
          built = "app.exe\nsdl-prefix/src/sdl-stamp/sdl-download\n";
          targets = [ (program "app.exe" (links "-lSDL3")) ];
          unlinked = "SDL3\n";
        })
        (answer {
          asked = [ external file (call "ExternalProject_Add" [ "own" "SOURCE_DIR" "own" ]) ];
          built = "app.exe\nown-prefix/src/own-stamp/own-download\n";
        }).notes
      ];
    expected =
      let
        downloads = "the project downloads these when it is configured or built, which nova-nix init does not pin: ";
      in
      [
        (downloads + "raylib, sdl, https://example.invalid/CPM.cmake\n" + after "CMake Error: no raylib\n")
        (downloads + "sdl")
        [ noRules ]
      ];
  };

  "an archive in the project is unpacked, and is no download" = {
    expr =
      (answerTo (
        { unpacks, ... }:
        file:
        (kept (
          if unpacks then
            { }
          else
            stopped "CMake Error: no words\n" {
              fetched = "words\n";
              asked = [ (call "FetchContent_Declare" [ "Words" "URL" "ext/words.zip" ]) ];
            }
        )).${file}
      )).notes;
    expected = [ noRules ];
  };

  "what is in the project's folder counts: an empty submodule, presets, and a file named BUILD" = {
    expr =
      let
        ofProject =
          project:
          import ../../init/cmake.nix {
            project = toString ./init-cmake;
            name = "folder";
            names = { };
            look = _: file: (kept project).${file};
          };
      in
      [
        (ofProject (stopped "CMake Error: ext/json is not an existing directory\n" { })).refusal
        (ofProject (stopped "CMake Error: no compiler\n" { })).refusal
        (ofProject { }).notes
        (builtins.match ".*(cmakeBuildDir[^\n]*).*" (ofProject { }).expression)
      ];
    expected =
      let
        empty = "the folders of these git submodules are empty: ext/json; git submodule update --init --recursive fills them in a clone of the project";
      in
      [
        (empty + "\n" + after "CMake Error: ext/json is not an existing directory\n")
        (after "CMake Error: no compiler\n")
        [
          "the project has a CMakePresets.json, whose presets the recipe does not use"
          noRules
          empty
        ]
        [ "cmakeBuildDir = \"build-cmake\";" ]
      ];
  };

  "what install rules leave out is a program's DLL, or named" = {
    expr =
      let
        found = answer {
          targets = [
            (program "bin/app.exe" (needs "libcore.dll"))
            (program "tests.exe" { })
            (dll "libcore.dll" { })
          ];
          installed = [ "bin/app.exe" "." ];
        };
      in
      [ (attributesOf found) found.notes ];
    expected = [
      (tools + postInstall [ "libcore.dll" ])
      [ "the project builds these, which its install rules leave out: tests.exe" ]
    ];
  };

  "install rules for data are run, and the programs copied besides" = {
    expr = attributes { installed = [ "." ]; };
    expected = tools + postInstall [ "app.exe" ];
  };

  "install rules that stop where they are tried are run, with a note that says so" = {
    expr =
      let
        found = answer { rules = [ { type = "file"; } ]; stopped = "\n  cannot find\n  a.dat\n"; };
      in
      [ (attributesOf found) found.notes ];
    expected = [
      (tools + "}\n")
      [
        "the project's install rules need more than init can try them with, so what they leave out is not known: cannot find a.dat"
      ]
    ];
  };

  "a library's rules leave its example out" = {
    expr = answer { rules = [ { type = "export"; } ]; installed = [ "." ]; };
    expected = {
      found = "a CMake project, app 1.2";
      notes = [ "the project builds these, which its install rules leave out: app.exe" ];
      expression = (answer { targets = [ ]; installed = [ "." ]; }).expression;
    };
  };

  "of two programs of a name one is copied, and the other named" = {
    expr =
      let
        found = answer { targets = [ (program "one/tool.exe" { }) (program "two/Tool.exe" { }) ]; };
      in
      [ (attributesOf found) found.notes ];
    expected = [
      (tools + installPhase [ "one/tool.exe" ])
      [
        "the project builds more than one program or DLL of a name, and these are not in the package: two/Tool.exe"
        noRules
      ]
    ];
  };

  "a project inside gives the package the DLLs a program needs, and is named with the rest" = {
    expr =
      let
        found = answer {
          targets = [
            (program "app.exe" (needs "libengine.a"))
            (target "STATIC_LIBRARY" "libengine.a" (inner // needs "ext/SDL2.dll"))
            (dll "ext/SDL2.dll" inner)
            (dll "ext/other.dll" inner)
            (program "ext/testsdl.exe" (inner // needs "ext/other.dll"))
          ];
          innerRules = [ { type = "target"; } ];
          installed = [ "ext/testsdl.exe" ];
          rules = [ ];
        };
      in
      [ (attributesOf found) found.notes ];
    expected = [
      (tools + installPhase [ "app.exe" "ext/SDL2.dll" ])
      [
        "the project builds these for a project inside it, and they are not in the package: other.dll (brought), testsdl.exe (brought)"
        noRules
      ]
    ];
  };

  "where the root project has no program, those of the projects inside are the package's" = {
    expr = attributes { targets = [ (program "server/server.exe" inner) ]; };
    expected = tools + installPhase [ "server/server.exe" ];
  };

  # The file is it's ${here} ''.exe, in the shell's quotes and then in Nix's.
  "names of the project are text to Nix and to the shell" = {
    expr = attributes {
      targets = [ (program "-x.exe" { }) (program "../it's \${here} ''.exe" { }) ];
    };
    expected =
      tools
      + installPhase [
        "'./-x.exe'"
        "'./../it'\\'''s ''\${here} '\\''''\\'''.exe'"
      ];
  };

  "a name is one that a store path can have" = {
    expr = (answer { cache = "CMAKE_PROJECT_NAME:STATIC=..a \"b\${c}\n"; }).found;
    expected = "a CMake project, a-b-c";
  };

  "a project that does not name itself, or not in ASCII, is named as its folder where that has a name" = {
    expr =
      let
        found =
          folder: name:
          (answerNamed folder (_: file: (kept { cache = "CMAKE_PROJECT_NAME:STATIC=${name}\n"; }).${file})).found;
      in
      [ (found "folder" "Project") (found "folder" "??") (found "" "Project") (found "??" "??") ];
    expected = map (name: "a CMake project, ${name}") [ "folder" "folder" "project" "project" ];
  };

  "a project with nothing to package is refused" = {
    expr = refusal { targets = [ (target "STATIC_LIBRARY" "libx.a" { }) ]; };
    expected = "the project builds no program and no DLL and installs no file, so its package would be empty";
  };
}
