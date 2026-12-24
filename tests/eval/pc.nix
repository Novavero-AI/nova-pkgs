# Tests of pkgs.pc: the plan it makes of each kind of setting, which nova-nix
# reads by these names, and settings that are in more than one file.
# tests/messages.sh has what it refuses.
let
  pkgs = import ../.. { };
  changes = settings: (pkgs.pc settings).changes;

  explorerKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced";
  themeKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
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

  # The source is a path on the PC, and nothing of it is in the store.
  testAFileIsNotCopiedToTheStore = {
    expr = builtins.hasContext (builtins.toJSON (pkgs.pc { files.a = ../lib/fixtures.nix; }));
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

  testANamedSettingThatIsFalseIsSet = {
    expr = map (change: change.value) (changes {
      explorer.showFileExtensions = false;
      theme.dark = false;
    });
    expected = [
      1
      1
      1
    ];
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
