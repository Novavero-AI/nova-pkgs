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

  commit = digit: concatStringsSep "" (builtins.genList (_: digit) 40);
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

  answerIn =
    project: name: look:
    import ../../init/cmake.nix {
      project = toString project;
      inherit name;
      pkgs.lib = import ../../lib;
      names = {
        cmake = {
          ZLIB = "zlib";
          SDL2 = "SDL2";
          Threads = null;
          PkgConfig = "pkg-config";
          Vulkan = "vulkan-loader";
          "Vulkan::glslc" = "shaderc";
        };
        pkg-config.sdl2 = "SDL2";
        link.z = "zlib";
      };
      inherit look servers;
      unknown = "an argument of a later nova-nix";
    };
  answerNamed = answerIn ./.;
  answerTo = answerNamed "folder";
  # The answer to a project whose looks all keep the same.
  answer = project: answerTo (_: file: (kept project).${file});
  refusal = project: (answer project).refusal;
  stopped = errors: project: { status = "1\n"; inherit errors; } // project;

  upper = builtins.replaceStrings [ "a" "b" "c" "d" "e" "f" ] [ "A" "B" "C" "D" "E" "F" ];

  # What the servers hold, of which each file is the same one.
  file = ./init-cmake/held/README;
  repository = "https://example.invalid/git";
  servers = {
    refs = url: if url == "https://example.invalid/headless" then ''
      001e# service=git-upload-pack
      015f${commit "9"} refs/heads/master multi_ack agent=git
    '' else ''
      001e# service=git-upload-pack
      015f${commit "1"} HEAD multi_ack symref=HEAD:refs/heads/main agent=git
      003f${commit "8"} refs/heads/a/origin/b
      003f${commit "1"} refs/heads/main
      003f${commit "2"} refs/heads/next
      003f${commit "3"} refs/heads/same
      003f${commit "4"} refs/tags/R_2
      003f${commit "4"} refs/tags/a''\r''${b}
      003f${commit "4"} refs/tags/main
      003f${commit "6"} refs/tags/noted
      003f${commit "7"} refs/tags/noted^{}
      003f${commit "5"} refs/tags/same
      003f${commit "3"} refs/tags/v3
    '';
    file = _: file;
  };
  declare = name: args: call "FetchContent_Declare" ([ name ] ++ args);
  download = args: call "file" ([ "DOWNLOAD" "https://example.invalid/one" ] ++ args);
  # The answer to a project that asks so, by the state of a look, and stops
  # without these contents.
  fetching = fetchingIn ./.;
  fetchingIn =
    project: askedIn: contents:
    answerIn project "folder" (
      { downloads, ... }@state:
      file:
      let
        absent = builtins.filter (name: !(downloads ? "${name}-src")) contents;
        asked = askedIn state;
      in
      (kept (if absent == [ ] then { inherit asked; } else stopped "no\n" { inherit asked; fetched = textOf absent; })).${file}
    );
  fetchingOne = args: fetching (_: [ (declare "x" args) ]) [ "x" ];
  branches = "the project takes the newest commit of these branches, and the recipe that of today: ";
  unhashed = "the project gives no hash of these downloads, and the recipe has them as they are today: ";
  refusedFor = reason: "${downloading}x (${reason})\n${after "no\n"}";
  downloading = "the project downloads these when it is configured or built, which nova-nix init does not pin: ";
  after = errors: "the project does not build:\n\n${errors}";
  unpack = ''
    ${""}    # As CMake, without the folder that is all that the archive holds.  A
        # .DS_Store does not count.
        unpack() (
          mkdir "$2-archive"
          cmake -E chdir "$2-archive" cmake -E tar xf "$1"
          GLOBIGNORE=$2-archive/.DS_Store
          set -- "$2" "$2-archive"/*
          [ $# = 2 ] && [ -d "$2" ] || set -- "$1" "$1-archive"
          mv "$2" "$1"
        )
  '';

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
            # Without git's files, this recipe, the link to an earlier result and
            # any build folder, which is one that holds a CMakeCache.txt.
            filter =
              path: type:
              !(builtins.elem (baseNameOf path) [ ".git" "CMakeCache.txt" ])
              && path != toString (./. + "/default.nix")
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

  "a component is in a package of its own where the names have it" = {
    expr = map (arguments: attributes { asked = [ (call "find_package" arguments) ]; }) [
      [ "Vulkan" "1.1" "REQUIRED" "COMPONENTS" "glslc" "dxc" ]
      [ "Vulkan" "REQUIRED" ]
      [ "ZLIB" "COMPONENTS" "glslc" ]
    ];
    expected = map (inputs: tools + "  buildInputs = [ ${inputs} ];\n" + installPhase [ "app.exe" ]) [
      "pkgs.shaderc pkgs.vulkan-loader"
      "pkgs.vulkan-loader"
      "pkgs.zlib"
    ];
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
          asked = [
            external
            file
            (call "FetchContent_Populate" [ "lua" "URL" "https://example.invalid/lua.zip" ])
          ];
          built = "app.exe\nsdl-prefix/src/sdl-stamp/sdl-download\n";
          targets = [ (program "app.exe" (links "-lSDL3")) ];
          unlinked = "SDL3\n";
        })
        (answer {
          asked = [ external file (call "ExternalProject_Add" [ "own" "SOURCE_DIR" "own" ]) ];
          built = "app.exe\nown-prefix/src/own-stamp/own-download\n";
        }).notes
      ];
    expected = [
      "${downloading}raylib (it has no declaration to read), sdl (ExternalProject_Add downloads it during the build), https://example.invalid/CPM.cmake (its path does not start with CMAKE_BINARY_DIR)\n${after "CMake Error: no raylib\n"}"
      "${downloading}sdl (ExternalProject_Add downloads it during the build), lua (FetchContent_Populate with a source downloads it each time)"
      [
        noRules
        "the project downloads these when it is configured, which the recipe does not pin: https://example.invalid/CPM.cmake (its path does not start with CMAKE_BINARY_DIR)"
      ]
    ];
  };

  "a content that FetchContent would download is in the recipe, by its commit or its hash" = {
    expr =
      let
        found = fetching (_: [
          (declare "Ray" [ "GIT_REPOSITORY" repository "GIT_TAG" "noted" "PATCH_COMMAND" "" ])
          (declare "ray" [ "URL" "https://example.invalid/other.zip" ])
          (declare "sfml.x" [ "GIT_REPOSITORY" repository "GIT_TAG" "origin/next" "GIT_SUBMODULES" "" "SYSTEM" ])
          (declare "lua" [ "URL" "https://example.invalid/one" "URL_HASH" "MD5=${upper (builtins.hashFile "md5" file)}" ])
          (declare "words" [ "URL" "init-cmake/held/../held/README" ])
          (declare "own" [ "URL" "init-cmake/held" ])
        ]) [ "ray" "sfml.x" "lua" "words" "own" ];
      in
      [
        (builtins.head (builtins.split "pkgs[.]std" found.expression))
        (builtins.head (builtins.match ".*(  cmakeFlags.*)  installPhase.*" found.expression))
        (builtins.tail found.notes)
      ];
    expected = [
      ''
        let
          # What CMake would download.
          downloads = {
            lua-src = pkgs.fetchurl {
              name = "download";
              url = "https://example.invalid/one";
              sha256 = "${builtins.hashFile "sha256" file}";
            };
            ray-src = builtins.fetchGit {
              url = "https://example.invalid/git";
              rev = "${commit "7"}"; # "noted"
              shallow = true;
              submodules = true;
            };
            "sfml.x-src" = builtins.fetchGit {
              url = "https://example.invalid/git";
              rev = "${commit "2"}"; # "origin/next"
              shallow = true;
              submodules = false;
              exportIgnore = false;
            };
          };
        in
      ''
      (
        "  cmakeFlags = [ \"-DFETCHCONTENT_FULLY_DISCONNECTED=ON\" ];\n"
        + "  # CMake looks here first.  They are copies, which the build may write to.\n"
        + "  preConfigure = ''\n${unpack}    rm -rf build/_deps\n    mkdir -p build/_deps\n    "
        + builtins.replaceStrings [ "\n" ] [ "\n    " ] ''
              unpack "''${downloads.lua-src}" build/_deps/lua-src
              cp -r "$PWD"/init-cmake/held build/_deps/own-src
              cp -r "''${downloads.ray-src}" build/_deps/ray-src
              cp -r "''${downloads."sfml.x-src"}" build/_deps/sfml.x-src
              unpack "$PWD"/init-cmake/held/README build/_deps/words-src
        ''
        + "chmod -R u+w build/_deps\n  '';\n"
      )
      [ "the project takes the newest commit of these branches, and the recipe that of today: sfml.x (next)" ]
    ];
  };

  "a text of the project is a string in the recipe, or refused" = {
    expr = [
      (builtins.match ".*rev = [^#]*(# [^\n]*)\n.*"
        (fetchingOne [ "GIT_REPOSITORY" repository "GIT_TAG" "a\r\${b}" ]).expression
      )
      (fetching (_: [ (declare "\$(x)" [ "URL" "https://example.invalid/one" ]) ]) [ "\$(x)" ]).refusal
    ];
    expected = [
      [ "# \"a\\r\\\${b}\"" ]
      "${downloading}\$(x) (it has no declaration to read)\n${after "no\n"}"
    ];
  };

  "a GIT_TAG is the commit that git takes for it, and a branch is noted" = {
    expr = map (
      tag:
      let
        found = fetchingOne [ "GIT_REPOSITORY" repository "GIT_TAG" tag ];
      in
      [ tag ]
      ++ (if found ? refusal then [ found.refusal ] else
        builtins.match ".*rev = \"([0-9a-f])[0-9a-f]*\";.*" found.expression
        ++ map (builtins.replaceStrings [ branches ] [ "" ]) (builtins.tail found.notes))
    ) [ "R_2" "main" "same" "origin/same" "noted" "next" "v3" "a/origin/b" "origin/a/origin/b" (commit "A") "" "HEAD" ];
    expected = [
      [ "R_2" "4" ]
      [ "main" "1" "x (main)" ]
      [ "same" "5" ]
      [ "origin/same" "3" "x (same)" ]
      [ "noted" "7" ]
      [ "next" "2" "x (next)" ]
      [ "v3" "3" ]
      [ "a/origin/b" "8" "x (a/origin/b)" ]
      [ "origin/a/origin/b" "8" "x (a/origin/b)" ]
      [ (commit "A") "a" ]
      [ "" (refusedFor "https://example.invalid/git has no tag and no branch master, so GIT_TAG has to be a whole commit") ]
      [ "HEAD" (refusedFor "https://example.invalid/git has no tag and no branch HEAD, so GIT_TAG has to be a whole commit") ]
    ];
  };

  "a server that has no HEAD tells its refs, and no GIT_TAG is the branch master" = {
    expr = builtins.match ".*rev = \"([0-9a-f])[0-9a-f]*\";.*"
      (fetchingOne [ "GIT_REPOSITORY" "https://example.invalid/headless" ]).expression;
    expected = [ "9" ];
  };

  "options that do not change what is downloaded are not refused, and a missing hash is noted" = {
    expr = map (args: (fetchingOne args).notes) [
      [
        "URL" "https://example.invalid/one" "PATCH_COMMAND" "" "UPDATE_COMMAND" "BUILD_COMMAND" "make" "all"
        "DOWNLOAD_NO_PROGRESS" "TRUE" "SOURCE_SUBDIR" "JUCE" "SYSTEM" "FIND_PACKAGE_ARGS" "NAMES" "OTHER" "COMPONENTS" "PATCH_COMMAND" "x"
      ]
      [ "GIT_REPOSITORY" repository "GIT_TAG" "v3" "GIT_SHALLOW" "OFF" "GIT_SUBMODULES_RECURSE" "ON" ]
      [ "URL" "https://example.invalid/one" "URL_MD5" (builtins.hashFile "md5" file) ]
      [ "URL" "https://example.invalid/one" "https://example.invalid/two" "URL_HASH" "SHA256=${builtins.hashFile "sha256" file}" ]
      [ "URL" "init-cmake/held/README" ]
    ];
    expected = [ [ noRules "${unhashed}x" ] [ noRules ] [ noRules ] [ noRules ] [ noRules ] ];
  };

  "GIT_SUBMODULES that is given nothing means all of them" = {
    expr = builtins.match ".*submodules = ([a-z]*);.*preConfigure = ''\n *([a-z]*) .*" (fetchingOne [ "GIT_REPOSITORY" repository "GIT_TAG" "v3" "GIT_SUBMODULES" ]).expression;
    expected = [ "true" "rm" ];
  };

  "a file of the project is one in its folder and not in its build folder" = {
    expr = map (
      url:
      let
        found = fetchingIn ./init-cmake (_: [ (declare "x" [ "URL" url ]) ]) [ "x" ];
      in
      if found ? refusal then found.refusal else builtins.match "pkgs.*\"[$]PWD\"/([^ ]*) .*" found.expression
    ) [
      "held/README"
      "./held/x/..//../Held"
      "build-cmake/README"
      "held/../BUILD-cmake/README"
      "../init-cmake.nix"
      "held/.."
      "older"
      "older/CMakeCache.txt"
    ];
    expected = [ [ "held/README" ] [ "Held" ] ] ++ map refusedFor (
      builtins.genList (_: "init pins what is at an http address, in git or as a file, or in the project") 6
    );
  };

  "a content that the recipe cannot have is refused with the reason" = {
    expr = [
      (refusal (stopped "no\n" {
        fetched = "x\n";
        asked = [ (declare "x" [ "URL" "https://example.invalid/one" ]) ];
      }))
    ]
    ++ map (args: (fetchingOne args).refusal) (
      map (option: [ "GIT_REPOSITORY" repository option "git" "apply" ]) [
        "PATCH_COMMAND"
        "UPDATE_COMMAND"
        "DOWNLOAD_COMMAND"
        "SOURCE_DIR"
        "GIT_SUBMODULES"
        "HTTP_HEADER"
        "AN_OPTION_OF_A_LATER_CMAKE"
      ]
      ++ [
        [ "URL" "https://example.invalid/one" "PATCH_COMMAND" "TOUCH" "x" ]
        [ "GIT_REPOSITORY" repository "GIT_SUBMODULES" "MID" ]
        [ "GIT_REPOSITORY" repository "GIT_SUBMODULES_RECURSE" "OFF" ]
        [ "URL" "https://example.invalid/one" "https://example.invalid/two" ]
        [ "URL" "https://example.invalid/one" "DOWNLOAD_NO_EXTRACT" "TRUE" ]
        [ "GIT_REPOSITORY" "git@example.invalid:x" "URL" "https://example.invalid/one" ]
        [ "URL" "httpd/gone.zip" ]
        [ "URL" "https://example.invalid/one" "URL_HASH" "SHA256=${commit "0"}" ]
        [ "URL" "https://example.invalid/one" "URL_MD5" (commit "A") ]
        [ "URL" "https://example.invalid/one" "URL_HASH" "SHA3_256=${commit "0"}" ]
        [ "URL" "init-cmake/held/README" "URL_HASH" "SHA1=${commit "0"}" ]
      ]
    );
    expected = map refusedFor [
      "the project does not look for it in build/_deps"
      "it uses PATCH_COMMAND"
      "it uses UPDATE_COMMAND"
      "it uses DOWNLOAD_COMMAND"
      "it uses SOURCE_DIR"
      "GIT_SUBMODULES names some of its submodules, and init takes all or none"
      "it uses HTTP_HEADER"
      "it uses AN_OPTION_OF_A_LATER_CMAKE"
      "it uses PATCH_COMMAND"
      "GIT_SUBMODULES names some of its submodules, and init takes all or none"
      "it uses GIT_SUBMODULES_RECURSE"
      "its URL is a list without a hash, of which CMake takes the first that answers"
      "it uses DOWNLOAD_NO_EXTRACT"
      "init pins what is at an http address, in git or as a file, or in the project"
      "init pins what is at an http address, in git or as a file, or in the project"
      "it does not have the SHA256 hash that the project gives it"
      "it does not have the MD5 hash that the project gives it"
      "init cannot check the SHA3_256 hash that the project gives it"
      "it does not have the SHA1 hash that the project gives it"
    ];
  };

  "the first declaration of a content may be in another content, which only a later look has" = {
    expr =
      let
        ofTag = tag: declare "x" [ "GIT_REPOSITORY" repository "GIT_TAG" tag ];
        other = declare "other" [ "URL" "https://example.invalid/one" ];
        ofNested =
          nested:
          fetching ({ downloads, ... }: [ other ] ++ (if downloads ? other-src then [ nested ] else [ ]) ++ [ (ofTag "v3") ]) [
            "other"
            "x"
          ];
      in
      [
        (builtins.match ".*rev = [^#]*(# [^\n]*)\n.*" (ofNested (ofTag "noted")).expression)
        (ofNested (declare "x" [ "URL" "https://example.invalid/one" "PATCH_COMMAND" "git" "apply" ])).refusal
      ];
    expected = [
      [ "# \"noted\"" ]
      "${downloading}x (it uses PATCH_COMMAND)"
    ];
  };

  "a content that CMake finds as a package of the set is no download" = {
    expr = map (
      { name, isFound }:
      let
        found = answerTo (
          { inputs, downloads, ... }:
          file:
          let
            project.asked = [
              (declare name [ "URL" "https://example.invalid/one" "FIND_PACKAGE_ARGS" ])
              (call "find_package" [ name "QUIET" ] // { file = "FetchContent.cmake"; })
            ];
          in
          (kept (
            if isFound && inputs == [ "zlib" ] then
              project
            else if downloads != { } then
              project // { not-found = name; }
            else
              stopped "no\n" project // { fetched = "${name}\n"; }
          )).${file}
        );
      in
      [ (builtins.match ".*    ([a-z]*-src) = .*" found.expression) found.notes ]
    ) [
      { name = "ZLIB"; isFound = true; }
      { name = "ZLIB"; isFound = false; }
      { name = "Threads"; isFound = false; }
    ];
    expected = [
      [ null [ noRules ] ]
      [ [ "zlib-src" ] [ noRules "${unhashed}zlib" ] ]
      [ [ "threads-src" ] [ noRules "${unhashed}threads" ] ]
    ];
  };

  "a content that is not there yet is no library that the linker lacks" = {
    expr =
      builtins.match ".*  buildInputs.*"
        (answerTo (
          { downloads, ... }:
          file:
          (kept (
            { asked = [ (declare "z" [ "URL" "https://example.invalid/one" ]) ]; }
            // (
              if downloads ? z-src then
                { }
              else
                {
                  fetched = "z\n";
                  unlinked = "z\n";
                  targets = [ (program "app.exe" (links "-lz")) ];
                }
            )
          )).${file}
        )).expression;
    expected = null;
  };

  "a file that the project downloads is put where it is for, after the contents" = {
    expr =
      let
        found = fetching (
          { downloads, ... }:
          [
            (declare "x" [ "URL" "https://example.invalid/one" ])
            (call "FetchContent_SetPopulated" [ "x" "SOURCE_DIR" "build/_deps/x-src" ])
            (download [ "build/let" "STATUS" "THE_STATUS" "LOG" "THE_LOG" "EXPECTED_MD5" (builtins.hashFile "md5" file) ])
            (download [ "build/_deps/x-src/words" "EXPECTED_HASH" "SHA1=${builtins.hashFile "sha1" file}" ])
          ]
          # A call that the project makes only where there is no file.
          ++ guarded downloads
        ) [ "x" ];
        copies = { expression, ... }: builtins.match ".*preConfigure = ''\n(.*)  '';\n  installPhase.*" expression;
        guarded = downloads: if downloads ? "a/\${b}'s" then [ ] else [ (download [ "build/a/\${b}'s" ]) ];
      in
      [
        found.notes
        (builtins.concatMap (builtins.match " *(.*) = pkgs.fetchurl [{]") (
          builtins.filter (line: builtins.match ".*fetchurl.*" (toString line) != null) (builtins.split "\n" found.expression)
        ))
        (copies found)
        (copies (fetching ({ downloads, ... }: guarded downloads) [ ]))
      ];
    expected =
      let
        guarded = textOf [
          "    mkdir -p build/a"
          "    cp \"\${downloads.\"a/\\\${b}'s\"}\" './build/a/''\${b}'\\'''s'"
          "    chmod u+w './build/a/''\${b}'\\'''s'"
        ];
      in
      [
        [ noRules "${unhashed}https://example.invalid/one, x" ]
        [ "\"_deps/x-src/words\"" "\"a/\\\${b}'s\"" "\"let\"" "x-src" ]
        [
          (
            unpack
            + ''
              ${"  "}  rm -rf build/_deps
                  mkdir -p build/_deps
                  unpack "''${downloads.x-src}" build/_deps/x-src
                  chmod -R u+w build/_deps
                  mkdir -p build/_deps/x-src
                  cp "''${downloads."_deps/x-src/words"}" build/_deps/x-src/words
                  chmod u+w build/_deps/x-src/words
            ''
            + guarded
            + ''
              ${"  "}  mkdir -p build
                  cp "''${downloads."let"}" build/let
                  chmod u+w build/let
            ''
          )
        ]
        [ guarded ]
      ];
  };

  "a content whose folder is there is refused, unless the recipe fills that or it is no download" = {
    expr =
      let
        url = [ "URL" "https://example.invalid/one" ];
        ours = "build/_deps/x-src";
        into = folder: download [ "${folder}/a" "EXPECTED_MD5" (builtins.hashFile "md5" file) ];
        given = name: folder: call "set" [ "FETCHCONTENT_SOURCE_DIR_${name}" folder "CACHE" "PATH" ];
        populated = folder: call "FetchContent_SetPopulated" [ "X" "SOURCE_DIR" folder ];
        there =
          folder: options: calls:
          (answer { asked = [ (declare "X" options) (populated folder) ] ++ calls; }).refusal or "found";
      in
      [
        (there ours url [ (into ours) (call "FetchContent_SetPopulated" [ "ZLIB" ]) ])
        (there "build/_deps//x-src" url [ (into ours) ])
        (there "ext/x" [ "SOURCE_DIR" "ext/x" "DOWNLOAD_COMMAND" "" ] [ ])
        (there "ext/x" (url ++ [ "SOURCE_DIR" "build/x" ]) [ (given "X" "ext/x") ])
        (there ours (url ++ [ "PATCH_COMMAND" "git" "apply" ]) [ (into ours) ])
        (there "build/x" [ "GIT_REPOSITORY" repository "SOURCE_DIR" "build/x" ] [ ])
        (there "build/x" (url ++ [ "SOURCE_DIR" "build/x" ]) [ (into "build/x") ])
        (there "ext/x" [ "URL" "init-cmake/held/README" "SOURCE_DIR" "ext/x" ] [ ])
        (there "ext/x" [ "SOURCE_DIR" "ext/x" "DOWNLOAD_COMMAND" "git" "clone" ] [ ])
        (there "build/deps/x-src" url [ (into "build/deps/x-src") (given "X" "ext/x") (given "Y" "build/deps/x-src") ])
        (answer { asked = [ (populated "ext/x") ]; }).refusal
      ];
    expected = [ "found" "found" "found" "found" ] ++ map (reason: "${downloading}x (${reason})") [
      "it uses PATCH_COMMAND"
      "it uses SOURCE_DIR"
      "it uses SOURCE_DIR"
      "it uses SOURCE_DIR"
      "it uses SOURCE_DIR"
      "the project does not look for it in build/_deps"
      "it has no declaration to read"
    ];
  };

  "a file that the recipe cannot have is named, or refused where CMake stops" = {
    expr =
      let
        asked = [
          (download [ "build/news" "STATUS" "s" ])
          (download [ "build/words" "EXPECTED_MD5" (commit "A") ])
          (download [ "build/words" "EXPECTED_HASH" "SHA1=${commit "0"}" ])
          (download [ "build/words" "RANGE_START" "5" ])
          (download [ "cmake/words" ])
          (call "file" [ "DOWNLOAD" "ftp://example.invalid/one" "build/words" ])
        ];
      in
      [
        (answer { inherit asked; }).notes
        (attributes { inherit asked; })
        (refusal (stopped "no\n" { inherit asked; }))
      ];
    expected =
      let
        files = concatStringsSep ", " [
          "https://example.invalid/one (it gives no hash, so CMake downloads it each time)"
          "https://example.invalid/one (it does not have the MD5 hash that the project gives it)"
          "https://example.invalid/one (it does not have the SHA1 hash that the project gives it)"
          "https://example.invalid/one (it uses RANGE_START)"
          "https://example.invalid/one (its path does not start with CMAKE_BINARY_DIR)"
          "ftp://example.invalid/one (init pins what is at an http address)"
        ];
      in
      [
        [ noRules "the project downloads these when it is configured, which the recipe does not pin: ${files}" ]
        (tools + installPhase [ "app.exe" ])
        "${downloading}${files}\n${after "no\n"}"
      ];
  };

  "a project that asks for something else in each look is refused" = {
    expr =
      (answerTo (
        { downloads, ... }:
        file:
        (kept {
          asked = [ (download [ "build/${toString (builtins.length (builtins.attrNames downloads))}" ]) ];
        }).${file}
      )).refusal;
    expected = "init has looked at the project 12 times, and it still asks for more: 11";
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

  "a look of a version that the set does not answer is refused" = {
    expr = import ../../init/cmake-look.nix { version = 2; recipe = null; };
    expected.refusal = "the package set answers version 1 of a look at a CMake project, and this nova-nix asks for version 2";
  };

  "a project with nothing to package is refused" = {
    expr = refusal { targets = [ (target "STATIC_LIBRARY" "libx.a" { }) ]; };
    expected = "the project builds no program and no DLL and installs no file, so its package would be empty";
  };
}
