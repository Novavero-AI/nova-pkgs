# Tests of pkgs.pc: the plan it makes of each kind of setting, which nova-nix
# reads by these names, and settings that are in more than one file.
# tests/messages.sh has what it refuses.
let
  pkgs = import ../.. { };
  changes = settings: (pkgs.pc settings).changes;

  twoOutputs = derivation {
    name = "two-outputs";
    system = "x86_64-windows";
    builder = "none";
    outputs = [
      "out"
      "bin"
    ];
  };

  explorerKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced";
  themeKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";

  # By name, the values that all the named settings stand for, set alike.
  everyNamedValue =
    isOn:
    builtins.listToAttrs (
      changes (
        builtins.mapAttrs (_: builtins.mapAttrs (_: _: isOn)) (import ../../pc/named-settings.nix)
      )
    );
in
import ../lib/run-tests.nix {
  testNothingSet = {
    expr = pkgs.pc { };
    expected = {
      form = "pc-1";
      changes = [ ];
    };
  };

  testFiles = {
    expr = changes {
      files.".gitconfig" = ../lib/fixtures.nix;
      files.".config/a.toml".text = "x = 1\n";
    };
    expected = [
      {
        kind = "file";
        path = ".config/a.toml";
        text = "x = 1\n";
      }
      {
        kind = "file";
        path = ".gitconfig";
        source = toString ../lib/fixtures.nix;
      }
    ];
  };

  # Each file is a change of its own, so what else is in the folder stays.
  testAFolderIsItsFiles = {
    expr = changes {
      files.".config/app" = ../lib/pc-folder;
      files.".config/app/own.toml".text = "";
    };
    expected = [
      {
        kind = "file";
        path = ".config/app/a.toml";
        source = toString ../lib/pc-folder/a.toml;
      }
      {
        kind = "file";
        path = ".config/app/themes/dark.toml";
        source = toString ../lib/pc-folder/themes/dark.toml;
      }
      {
        kind = "file";
        path = ".config/app/own.toml";
        text = "";
      }
    ];
  };

  # The source is a path on the PC, and nothing of it is in the store.
  testAFileIsNotCopiedToTheStore = {
    expr = builtins.hasContext (
      builtins.toJSON (
        pkgs.pc {
          files.a = ../lib/fixtures.nix;
          files.b = ../lib/pc-folder;
        }
      )
    );
    expected = false;
  };

  testVariables = {
    expr = changes {
      environment.variables = {
        EDITOR = "code --wait";
        HALF = "50%";
        TOOLS = "%USERPROFILE%\\tools";
      };
    };
    expected = [
      {
        kind = "variable";
        name = "EDITOR";
        value = "code --wait";
        expand = false;
      }
      {
        kind = "variable";
        name = "HALF";
        value = "50%";
        expand = false;
      }
      {
        kind = "variable";
        name = "TOOLS";
        value = "%USERPROFILE%\\tools";
        expand = true;
      }
    ];
  };

  testPathKeepsItsOrder = {
    expr = changes {
      environment.path = [
        "%USERPROFILE%\\bin"
        "C:\\a"
      ];
    };
    expected = [
      {
        kind = "pathEntry";
        entry = "%USERPROFILE%\\bin";
      }
      {
        kind = "pathEntry";
        entry = "C:\\a";
      }
    ];
  };

  # nova-nix builds a package from its derivation, and finds its programs in
  # the output that was asked for.  Where one switch adds both, they come after
  # the folders of environment.path.
  testPackages = {
    expr = changes {
      imports = [ { packages = [ pkgs.ninja ]; } ];
      packages = [ pkgs.hello ];
      environment.path = [ "C:\\a" ];
    };
    expected = [
      {
        kind = "pathEntry";
        entry = "C:\\a";
      }
    ]
    ++
      map
        (package: {
          kind = "package";
          path = package.outPath;
          drvPath = package.drvPath;
          output = "out";
        })
        [
          pkgs.ninja
          pkgs.hello
        ];
  };

  testAPackageIsTheOutputThatIsNamed = {
    expr = map ({ path, output, ... }: { inherit path output; }) (changes {
      packages = [ twoOutputs.bin ];
    });
    expected = [
      {
        path = twoOutputs.bin.outPath;
        output = "bin";
      }
    ];
  };

  testRegistryTypes = {
    expr = map (change: { ${change.name} = [ change.type change.value ]; }) (changes {
      registry."HKCU\\Software\\Example" = {
        a = 1;
        b = "text";
        c = [
          "one"
          "two"
        ];
        d = {
          type = "expandString";
          value = "%A%";
        };
      };
    });
    expected = [
      { a = [ "dword" 1 ]; }
      { b = [ "string" "text" ]; }
      {
        c = [
          "multiString"
          [
            "one"
            "two"
          ]
        ];
      }
      { d = [ "expandString" "%A%" ]; }
    ];
  };

  testRegistryPlace = {
    expr = changes { registry."HKCU\\Software\\Example"."Setting" = 1; };
    expected = [
      {
        kind = "registry";
        key = "HKCU\\Software\\Example";
        name = "Setting";
        type = "dword";
        value = 1;
      }
    ];
  };

  testNamedSettings = {
    expr = changes {
      explorer.showFileExtensions = true;
      taskbar.alignLeft = true;
      theme.dark = true;
    };
    expected = [
      {
        kind = "registry";
        key = explorerKey;
        name = "HideFileExt";
        type = "dword";
        value = 0;
        option = "explorer.showFileExtensions";
        area = "ShellState";
      }
      {
        kind = "registry";
        key = explorerKey;
        name = "TaskbarAl";
        type = "dword";
        value = 0;
        option = "taskbar.alignLeft";
      }
      {
        kind = "registry";
        key = themeKey;
        name = "AppsUseLightTheme";
        type = "dword";
        value = 0;
        option = "theme.dark";
        area = "ImmersiveColorSet";
      }
      {
        kind = "registry";
        key = themeKey;
        name = "SystemUsesLightTheme";
        type = "dword";
        value = 0;
        option = "theme.dark";
        area = "ImmersiveColorSet";
      }
    ];
  };

  testNamedSettingsThatAreTrue = {
    expr = everyNamedValue true;
    expected = {
      "" = "";
      AppsUseLightTheme = 0;
      Hidden = 1;
      HideFileExt = 0;
      LaunchTo = 1;
      MouseSpeed = "1";
      MouseThreshold1 = "6";
      MouseThreshold2 = "10";
      SearchboxTaskbarMode = 2;
      ShowTaskViewButton = 1;
      Start_TrackDocs = 1;
      SystemUsesLightTheme = 0;
      TaskbarAl = 0;
    };
  };

  # The short menu is Windows' own, so false has no value to set for it.
  testNamedSettingsThatAreFalse = {
    expr = everyNamedValue false;
    expected = {
      AppsUseLightTheme = 1;
      Hidden = 2;
      HideFileExt = 1;
      LaunchTo = 2;
      MouseSpeed = "0";
      MouseThreshold1 = "0";
      MouseThreshold2 = "0";
      SearchboxTaskbarMode = 0;
      ShowTaskViewButton = 0;
      Start_TrackDocs = 0;
      SystemUsesLightTheme = 1;
      TaskbarAl = 1;
    };
  };

  # Imported settings come first, and one that two files have alike is one.
  testImportsCountAsOne = {
    expr = changes {
      imports = [
        ../lib/pc-settings.nix
        {
          environment.path = [ "C:\\second" ];
          registry."HKCU\\Software\\Example".b = 2;
        }
      ];
      environment.path = [ "C:\\last" ];
      environment.variables.EDITOR = "vim";
      registry."HKCU\\Software\\Example".a = 1;
    };
    expected = [
      {
        kind = "variable";
        name = "EDITOR";
        value = "vim";
        expand = false;
      }
    ]
    ++
      map
        (entry: {
          kind = "pathEntry";
          inherit entry;
        })
        [
          "C:\\first"
          "C:\\second"
          "C:\\last"
        ]
    ++
      map
        (name: {
          kind = "registry";
          key = "HKCU\\Software\\Example";
          type = "dword";
          inherit name;
          value = if name == "a" then 1 else 2;
        })
        [
          "a"
          "b"
        ];
  };

  testAFileOfSettings = {
    expr = changes ../lib/pc-settings.nix;
    expected = changes (import ../lib/pc-settings.nix);
  };
}
