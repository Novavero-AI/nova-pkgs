# The unpack phase: copies a source directory, or unpacks an archive with
# busybox's tar, into the build directory, and goes into the directory it
# made.
#
# The prebuilt files of the archive that no build uses, which
# ci/unused-prebuilt.json lists, are removed.  One the archive does not hold
# stops the build, so a list that no longer matches is not kept.
export def --env phase [
  --source-root: string           # the directory, where the source makes several
  --exclude: list<string> = []    # patterns of an archive's files to leave in it
] {
  if $env.src? == null {
    error make --unspanned { msg: "unpack: the package has no src", help: "set src, or dontUnpack" }
  }
  cd $env.NIX_BUILD_TOP
  let before = ls --all | get name
  if ($env.src | path type) == dir {
    let name = $env.src | path basename | str replace --regex '^[0-9a-z]{32}-' ''
    cp --recursive $env.src $name
  } else {
    ^tar xf $env.src ...($exclude | each {|pattern| $"--exclude=($pattern)" })
    for file in $env.build.attrs.unusedPrebuilt {
      if not ($file | path exists) {
        error make --unspanned { msg: $"unpack: the source holds no ($file), which ci/unused-prebuilt.json names" }
      }
      rm $file
    }
  }
  let made = ls --all | where type == dir | get name | where {|n| $n not-in $before }
  let root = if $source_root != null {
    $source_root
  } else if ($made | length) == 1 {
    $made | first
  } else {
    error make { msg: $"unpack: the source made ($made | length) directories, ($made | str join ', '); name one in unpackPhase.sourceRoot" }
  }
  cd $root
  # A store directory's files are read-only, and so may be an archive's, which
  # the phases after this one are to change.
  ^chmod -R u+w .
  $env.build.sourceRoot = $env.PWD
}
