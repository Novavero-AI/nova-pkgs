# What a CMake project downloads, read from its calls for the recipe that
# cmake.nix writes.
#
# A download is a set of plain values, so that two can be compared:
#
#   name     its name in the recipe
#   label    what the project calls it
#   refusal  why the recipe cannot have it, or what it is:
#              git, commit, tag, branch, hasSubmodules  a git repository
#              url, sha256, isChecked                   a file on a server, and
#                                                       whether the call has its hash
#              file                                     a file or folder of the project
#   content  the name of what FetchContent declares, and isArchive where CMake
#            unpacks it
#   path     where the project downloads a file to
{
  pkgs,
  project,
  buildFolder,
  # Functions of cmake.nix.
  text,
  # In the place of a server, by URL: refs, a line for the commit and the name
  # of each ref of a git repository, and file, a path.
  servers,
}:
let
  inherit (builtins)
    addErrorContext
    any
    attrNames
    concatMap
    elem
    elemAt
    filter
    foldl'
    genList
    hashFile
    head
    length
    listToAttrs
    match
    replaceStrings
    stringLength
    substring
    tail
    ;
  inherit (text) captured lines lower pieces shellWord startsWith when words;

  # -------------------------------------------------------------------------
  # What the servers hold
  # -------------------------------------------------------------------------

  isAddress = url: match "https?://.*" (lower url) != null;
  server =
    if servers != null then
      servers
    else
      {
        # git's answer has a NUL, which no string of Nix holds.
        refs =
          url:
          builtins.readFile (
            pkgs.stdenv.mkDerivation {
              name = "refs";
              buildCommand = "tr '\\0' ' ' < \"${
                builtins.fetchurl { name = "refs"; url = "${url}/info/refs?service=git-upload-pack"; }
              }\" > \"$out\"";
            }
          );
        file = url: builtins.fetchurl { name = "download"; inherit url; };
      };
  fetching = label: addErrorContext "while fetching ${label}, which the project downloads";

  # -------------------------------------------------------------------------
  # From a call to a download
  # -------------------------------------------------------------------------

  # The options that are read here, and those that do not change what is
  # downloaded.
  known = words ''
    GIT_REPOSITORY GIT_TAG GIT_SUBMODULES GIT_SUBMODULES_RECURSE
    PATCH_COMMAND UPDATE_COMMAND UPDATE_DISCONNECTED GIT_SHALLOW GIT_PROGRESS
    URL URL_HASH URL_MD5 EXPECTED_HASH EXPECTED_MD5
    DOWNLOAD_NAME DOWNLOAD_EXTRACT_TIMESTAMP DOWNLOAD_NO_PROGRESS SHOW_PROGRESS
    TIMEOUT INACTIVITY_TIMEOUT TLS_VERIFY TLS_VERSION TLS_CAINFO LOG STATUS
    LOG_DOWNLOAD LOG_UPDATE LOG_PATCH
    USES_TERMINAL_DOWNLOAD USES_TERMINAL_UPDATE USES_TERMINAL_PATCH
    CONFIGURE_COMMAND BUILD_COMMAND INSTALL_COMMAND TEST_COMMAND
    PREFIX BINARY_DIR SOURCE_SUBDIR EXCLUDE_FROM_ALL SYSTEM
    OVERRIDE_FIND_PACKAGE FIND_PACKAGE_ARGS
  '';

  # What a call gives the options, and which of its options the recipe cannot
  # heed.  CMake tells an option by its name alone, and one that is not known
  # here may change what is downloaded.  What follows FIND_PACKAGE_ARGS is for
  # find_package.
  optionsOf =
    { first, rest, ... }:
    let
      call = foldl' (
        seen: word: if elem "FIND_PACKAGE_ARGS" seen then seen else seen ++ [ word ]
      ) [ first ] rest;
      pairs = genList (at: { name = elemAt call at; value = elemAt call (at + 1); }) (length call - 2);
      given = listToAttrs (filter ({ value, ... }: !(elem value ([ "" ] ++ known))) pairs);
      # The project chooses these texts, which may be in capitals.
      chosen = map (option: given.${option} or "") (words "GIT_TAG SOURCE_SUBDIR URL_MD5 EXPECTED_MD5 LOG STATUS");
      isRefused =
        option:
        if elem option [ "PATCH_COMMAND" "UPDATE_COMMAND" ] then
          given ? ${option}
        else if option == "GIT_SUBMODULES_RECURSE" then
          !(elem (lower (given.${option} or "")) [ "1" "on" "true" "yes" ])
        else
          match "[A-Z][A-Z0-9_]{2,}" option != null
          && !(elem option (known ++ chosen ++ [ "TRUE" "FALSE" "YES" "OFF" ]));
    in
    {
      inherit given;
      refused = filter isRefused (tail call);
      hasSubmodules = !(elem { name = "GIT_SUBMODULES"; value = ""; } pairs);
    };

  # A path from the project's folder, or null for one that leaves it, for one in
  # the build folder, whose files are of an earlier build, and for one in git's
  # folder, whose files can hold a password.
  within =
    path:
    let
      # A path of Nix has no .. in it.
      root = toString (/. + project);
      whole = toString (/. + "${project}/${path}");
      inside = substring (stringLength root + 1) (stringLength whole) whole;
    in
    if
      startsWith "${root}/" whole
      && !startsWith "${buildFolder}/" (lower "${inside}/")
      && !(elem ".git" (pieces "/" (lower inside)))
    then
      inside
    else
      null;

  # What the project has there, "regular" or "directory", or another word for
  # nothing that the recipe can have.  A link is not followed, since it may lead
  # out of the project, and Windows has more names for a file than the one that
  # its folder lists, such as GIT~1.  The recipe's source has no build folder.
  typeOf =
    path:
    (foldl' (
      { folder, type }:
      name:
      let
        entries = if type == "directory" then builtins.readDir folder else { };
        found = filter (entry: lower entry == lower name) (attrNames entries);
        next = "${folder}/${name}";
        isBuild = builtins.pathExists "${next}/CMakeCache.txt";
      in
      { folder = next; type = if found == [ ] || isBuild then "none" else entries.${head found}; }
    ) { folder = project; type = "directory"; } (pieces "/" path)).type;

  # A file on a server or of the project.  hash is what the project gives as its
  # hash, as CMake writes one, or a text that is none.
  fileAt =
    label: file: hash:
    let
      stated = match "([A-Z0-9_]+)=(.+)" hash;
      algorithm = head stated;
      actual =
        kind:
        fetching label (hashFile kind (if isAddress file then server.file file else project + "/${file}"));
    in
    if stated != null && !(elem algorithm [ "MD5" "SHA1" "SHA256" "SHA512" ]) then
      { refusal = "init cannot check the ${algorithm} hash that the project gives it"; }
    else if stated != null && actual (lower algorithm) != lower (elemAt stated 1) then
      { refusal = "it does not have the ${algorithm} hash that the project gives it"; }
    else if isAddress file then
      { url = file; sha256 = actual "sha256"; isChecked = stated != null; }
    else
      { inherit file; };

  # The download of a content that a call declares.
  pin =
    content: call:
    let
      inherit (optionsOf call) given refused hasSubmodules;

      git = given.GIT_REPOSITORY or "";
      tag = given.GIT_TAG or "master";
      answer = lines (fetching content (server.refs git));
      refs = listToAttrs (
        concatMap (
          line:
          let
            ref = match "[0-9a-f]*([0-9a-f]{40}) ([^ ]+)( .*)?" line;
          in
          when (ref != null) [ { name = elemAt ref 1; value = head ref; } ]
        ) answer
      );
      # The commit of a tag that has a message is not the tag's own.
      tagged = refs."refs/tags/${tag}^{}" or refs."refs/tags/${tag}" or null;
      # git takes a tag before a branch, but for the server's default branch,
      # the one that a clone has as its own.
      isDefault = elem tag (captured ".*symref=HEAD:refs/heads/([^ ]+).*" answer);
      branch = head (captured "origin/(.+)" [ tag ] ++ [ tag ]);
      isCommit = match "[0-9a-fA-F]{40}" tag != null;
      isBranch = !isCommit && (isDefault || tagged == null);
      commit =
        if isCommit then
          lower tag
        else if isBranch then
          refs."refs/heads/${branch}" or null
        else
          tagged;

      url = given.URL or "";
      file = if isAddress url then url else within url;
      type = if file == null then "none" else typeOf file;
    in
    {
      name = "${content}-src";
      label = content;
      inherit content;
    }
    // (
      if given ? GIT_SUBMODULES then
        { refusal = "GIT_SUBMODULES names some of its submodules, and init takes all or none"; }
      else if refused != [ ] then
        { refusal = "it uses ${head refused}"; }
      else if isAddress git && commit == null then
        { refusal = "${git} has no tag and no branch ${tag}, so GIT_TAG has to be a whole commit"; }
      else if isAddress git then
        {
          inherit git commit tag hasSubmodules;
          branch = when isBranch [ branch ];
        }
      else if given ? ${url} && !(given ? URL_HASH || given ? URL_MD5) then
        { refusal = "its URL is a list without a hash, of which CMake takes the first that answers"; }
      else if git != "" || !(isAddress url || elem type [ "regular" "directory" ]) then
        { refusal = "init pins what is at an http address, in git or as a file, or in the project"; }
      else if type == "directory" then
        { inherit file; }
      else
        fileAt content file (given.URL_HASH or "MD5=${given.URL_MD5 or ""}") // { isArchive = true; }
    );

  # The download of a file by a project's own call.
  place =
    { rest, ... }@call:
    let
      inherit (optionsOf call) given refused;
      url = head rest;
      path = elemAt rest 1;
    in
    {
      name = substring (stringLength buildFolder + 1) (stringLength path) path;
      label = url;
      inherit path;
    }
    // (
      if !isAddress url then
        { refusal = "init pins what is at an http address"; }
      else if !startsWith "${buildFolder}/" path then
        { refusal = "its path does not start with CMAKE_BINARY_DIR"; }
      else if refused != [ ] then
        { refusal = "it uses ${head refused}"; }
      else
        fileAt url url (given.EXPECTED_HASH or "MD5=${given.EXPECTED_MD5 or ""}")
    );

  # -------------------------------------------------------------------------
  # From a download to the recipe
  # -------------------------------------------------------------------------

  quoted = string: replaceStrings [ "\${" ] [ "\\\${" ] (builtins.toJSON string);
  attribute = name: if match "[a-z_][a-z0-9_-]*-src" name != null then name else quoted name;

  # The lines of the expression of what is not in the project.
  source =
    download:
    if download ? commit then
      [
        "builtins.fetchGit {"
        "  url = ${quoted download.git};"
        "  rev = \"${download.commit}\";${
          if download.commit == lower download.tag then "" else " # ${quoted download.tag}"
        }"
        "  shallow = true;"
        "  submodules = ${if download.hasSubmodules then "true" else "false"};"
      ]
      # A checkout has the files that .gitattributes keeps out of an archive.
      ++ when (!download.hasSubmodules) [ "  exportIgnore = false;" ]
      ++ [ "};" ]
    else
      [
        "pkgs.fetchurl {"
        "  name = \"download\";"
        "  url = ${quoted download.url};"
        "  sha256 = \"${download.sha256}\";"
        "};"
      ];

  # The lines of the shell that put it where CMake looks for it.
  put =
    { name, ... }@download:
    let
      # What is in the project is in the source that the build has unpacked.
      reference =
        if download ? file then
          "\"$PWD\"/${shellWord download.file}"
        else
          "\"\${downloads.${attribute name}}\"";
      folder = "${buildFolder}/_deps/${name}";
      path = shellWord download.path;
    in
    if download ? path then
      [
        "mkdir -p ${shellWord (dirOf download.path)}"
        "cp ${reference} ${path}"
        "chmod u+w ${path}"
      ]
    else if download ? isArchive then
      [ "unpack ${reference} ${folder}" ]
    else
      [ "cp -r ${reference} ${folder}" ];

  unpack = lines ''
    # As CMake, without the folder that is all that the archive holds.  A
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
in
{
  inherit optionsOf pin place;

  # The lines before a recipe's derivation.
  bindings =
    downloads:
    let
      fetched = filter (download: !(download ? file)) downloads;
    in
    when (fetched != [ ]) (
      [
        "let"
        "  # What CMake would download."
        "  downloads = {"
      ]
      ++ concatMap (
        { name, ... }@download:
        let
          expression = source download;
        in
        [ "    ${attribute name} = ${head expression}" ] ++ map (line: "    ${line}") (tail expression)
      ) fetched
      ++ [ "  };" "in" ]
    );

  # The attribute that puts them into the build folder, where an earlier build
  # may have left others.  A file may be for the folder of a content.
  copies =
    downloads:
    let
      contents = filter (download: download ? content) downloads;
      files = filter (download: download ? path) downloads;
    in
    [ "# CMake looks here first.  They are copies, which the build may write to." "preConfigure = ''" ]
    ++ map (line: "  ${line}") (
      when (contents != [ ]) (
        when (any (download: download ? isArchive) contents) unpack
        ++ [ "rm -rf ${buildFolder}/_deps" "mkdir -p ${buildFolder}/_deps" ]
        ++ concatMap put contents
        ++ [ "chmod -R u+w ${buildFolder}/_deps" ]
      )
      ++ concatMap put files
    )
    ++ [ "'';" ];
}
