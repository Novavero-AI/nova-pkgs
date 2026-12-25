# pkgs.pc settings
#
# The plan that makes a Windows PC what the settings ask for, for the user who
# is signed in: plain data, which `nova-nix pc` compares with the PC and
# applies.
#
# settings is a set, or the path of a file that gives one:
#
#   packages                     a list of packages, whose programs the user's
#                                Path finds: nova-nix builds or fetches them
#                                before it changes anything, and adds the folder
#                                bin of each at the end of the user's Path, as it
#                                does those of environment.path.  It takes
#                                nova-nix 0.23.0.0 or later
#   files."PATH"                 a file in the user's profile folder, PATH being
#                                below it: a path such as ./gitconfig, whose
#                                file it is a copy of, or { text = "..."; }.
#                                The path of a folder stands for each file in
#                                it, and other files beside those stay.  An empty
#                                folder makes nothing.  A link to a folder is
#                                refused, and so is a folder that a cloud
#                                service keeps, such as one in OneDrive
#   environment.variables.NAME   an environment variable of the user's, in which
#                                Windows replaces another that is named between
#                                percent signs, such as %USERPROFILE%
#   environment.path             a list of folders, added at the end of the
#                                user's Path, behind the entries it has, those of
#                                an earlier switch among them
#   registry."KEY"."NAME"        a value below HKEY_CURRENT_USER: a number is a
#                                DWORD, a string a REG_SZ, a list of strings a
#                                REG_MULTI_SZ, and for another type
#                                { type = "expandString"; value = "..."; }, the
#                                types being string, expandString, multiString,
#                                dword and qword
#   imports                      a list of more settings, all of which count as
#                                one with these
#
# and the settings of named-settings.nix, each true or false.
settings:
let
  inherit (builtins)
    attrNames
    attrValues
    concatLists
    concatMap
    isAttrs
    isInt
    isList
    isPath
    isString
    mapAttrs
    match
    pathExists
    readDir
    readFileType
    toJSON
    ;
  read = import ./read-settings.nix;
  inherit (read.types)
    listOfPackages
    listOfStrings
    one
    setOf
    string
    ;
  named = import ./named-settings.nix;

  file = one "a path such as ./gitconfig or { text = \"...\"; }" (
    value: isPath value || isAttrs value && attrNames value == [ "text" ] && isString value.text
  );
  registryValue =
    one "a number, a string, a list of strings or { type = \"...\"; value = ...; }"
      (
        value:
        isInt value
        || isString value
        || isList value && builtins.all isString value
        || isAttrs value && attrNames value == [ "type" "value" ]
      );

  chosen = read {
    inherit settings;
    known = {
      packages = listOfPackages;
      files = setOf file;
      environment = {
        variables = setOf string;
        path = listOfStrings;
      };
      registry = setOf (setOf registryValue);
    }
    // mapAttrs (_: mapAttrs (_: _: one "true or false" builtins.isBool)) named;
  };

  # What f makes of each name and value of a set, in the order of the names.
  each = f: set: attrValues (mapAttrs f set);

  # Windows replaces %NAME% in a value of the expanding type alone.
  namesVariable = text: match ".*%[^%]+%.*" text != null;

  typed =
    value:
    if isAttrs value then
      value
    else
      {
        type =
          if isInt value then
            "dword"
          else if isString value then
            "string"
          else
            "multiString";
        inherit value;
      };

  # The changes that make path a copy of source: one for a file, and one for
  # each file in a folder.  A link to a file is that file.  One to a folder is
  # refused, since it could lead back to a folder it is in.  With /. at its end
  # the path of a link is there only where it leads to a folder.  On Windows a
  # folder that a cloud service keeps reads as such a link too.
  copies =
    path: source:
    let
      kind = readFileType source;
    in
    if kind == "directory" then
      concatLists (each (name: _: copies "${path}/${name}" (source + "/${name}")) (readDir source))
    else if kind == "symlink" && pathExists "${toString source}/." then
      throw "pkgs.pc: files.${toJSON path} is ${toString source}, a link to a folder, or a folder that a cloud service keeps, and neither is read; use a plain folder with the same files, in a place that no cloud service keeps"
    else
      [
        {
          kind = "file";
          inherit path;
          # toString keeps the file where it is, and copies nothing to the
          # store.
          source = toString source;
        }
      ];

  files = concatLists (
    each (
      path: source:
      if isPath source then
        copies path source
      else
        [
          {
            kind = "file";
            inherit path;
            inherit (source) text;
          }
        ]
    ) chosen.files
  );

  variables = each (name: value: {
    kind = "variable";
    inherit name value;
    expand = namesVariable value;
  }) chosen.environment.variables;

  pathEntries = map (entry: {
    kind = "pathEntry";
    inherit entry;
  }) chosen.environment.path;

  packages = map (package: {
    kind = "package";
    path = package.outPath;
    inherit (package) drvPath;
    output = package.outputName;
  }) chosen.packages;

  registryValues = concatLists (
    each (
      key:
      each (
        name: value:
        {
          kind = "registry";
          inherit key name;
        }
        // typed value
      )
    ) chosen.registry
  );

  namedValues = concatLists (
    concatMap (
      group:
      each (
        name:
        { values, ... }@setting:
        let
          isOn = chosen.${group}.${name};
        in
        if isOn == null then
          [ ]
        else
          map (
            value:
            {
              kind = "registry";
              option = "${group}.${name}";
            }
            // removeAttrs setting [ "values" ]
            // value
          ) (values isOn)
      ) named.${group}
    ) (attrNames named)
  );
in
{
  # The form of the plan, which nova-nix reads by this name.
  form = "pc-1";
  changes = files ++ variables ++ pathEntries ++ packages ++ registryValues ++ namedValues;
}
