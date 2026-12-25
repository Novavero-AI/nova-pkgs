# The settings that stand for registry values, by group and name.  Each is true
# or false, and leaves its values as they are where it is not set.  It has
#
#   values   the registry values it stands for, given true or false
#   area     where the programs that run have to be told that it changed, the
#            word Windows has for the settings it is one of
let
  dword = key: name: value: {
    inherit key name value;
    type = "dword";
  };
  string = key: name: value: {
    inherit key name value;
    type = "string";
  };

  explorerKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced";
  mouseKey = "HKCU\\Control Panel\\Mouse";
  searchKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Search";
  themeKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";

  # The class of the short menu.  Explorer opens the full one where the user has
  # the class with no module.
  shortMenuKey = "HKCU\\Software\\Classes\\CLSID\\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}";
in
{
  # Whether File Explorer shows the extensions of file names it knows.
  explorer.showFileExtensions = {
    area = "ShellState";
    values = shown: [ (dword explorerKey "HideFileExt" (if shown then 0 else 1)) ];
  };

  # Whether File Explorer shows hidden files.
  explorer.showHiddenFiles = {
    area = "ShellState";
    values = shown: [ (dword explorerKey "Hidden" (if shown then 1 else 2)) ];
  };

  # Whether a new window of File Explorer opens to This PC, and not to Home.
  explorer.openToThisPC.values = isThisPC: [
    (dword explorerKey "LaunchTo" (if isThisPC then 1 else 2))
  ];

  # Whether a right click in File Explorer opens the full menu at once, which
  # takes effect when Explorer starts again; false leaves the menu as it is.
  explorer.fullContextMenu.values =
    isFull: if isFull then [ (string "${shortMenuKey}\\InprocServer32" "" "") ] else [ ];

  # Whether the mouse pointer moves further the faster the mouse is moved, which
  # Windows calls enhanced pointer precision.
  mouse.enhancePointerPrecision.values =
    isEnhanced:
    let
      number = name: value: string mouseKey name (if isEnhanced then value else "0");
    in
    [
      (number "MouseSpeed" "1")
      (number "MouseThreshold1" "6")
      (number "MouseThreshold2" "10")
    ];

  # Whether Windows remembers the files that are opened, for Start, File Explorer
  # and the jump lists; those it remembers already stay.
  start.showRecentFiles.values = shown: [
    (dword explorerKey "Start_TrackDocs" (if shown then 1 else 0))
  ];

  # Whether the taskbar's buttons begin at the left, and not in the middle.
  taskbar.alignLeft.values = isLeft: [ (dword explorerKey "TaskbarAl" (if isLeft then 0 else 1)) ];

  # Whether the taskbar has the search box.
  taskbar.showSearchBox.values = shown: [
    (dword searchKey "SearchboxTaskbarMode" (if shown then 2 else 0))
  ];

  # Whether the taskbar has the Task view button.
  taskbar.showTaskView.values = shown: [
    (dword explorerKey "ShowTaskViewButton" (if shown then 1 else 0))
  ];

  # Whether Windows and the apps that follow it are dark.
  theme.dark = {
    area = "ImmersiveColorSet";
    values = dark: [
      (dword themeKey "AppsUseLightTheme" (if dark then 0 else 1))
      (dword themeKey "SystemUsesLightTheme" (if dark then 0 else 1))
    ];
  };
}
