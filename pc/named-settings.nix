# The settings that stand for registry values, by group and name.  Each is true
# or false, and leaves its values as they are where it is not set.  It has
#
#   area     the word Windows has for the settings it is one of, by which
#            running programs are told that it changed
#   values   the registry values it stands for, given true or false
{
  # Whether File Explorer shows the extensions of file names it knows.
  explorer.showFileExtensions = {
    area = "ShellState";
    values = shown: [
      {
        key = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced";
        name = "HideFileExt";
        type = "dword";
        value = if shown then 0 else 1;
      }
    ];
  };

  # Whether Windows and the apps that follow it are dark.
  theme.dark = {
    area = "ImmersiveColorSet";
    values =
      dark:
      map
        (name: {
          key = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
          inherit name;
          type = "dword";
          value = if dark then 0 else 1;
        })
        [
          "AppsUseLightTheme"
          "SystemUsesLightTheme"
        ];
  };
}
