# shellcheck shell=bash
# A setup hook: unpacks a source with busybox's cp and tar.
#
# setup.sh unpacks a source directory with cp --preserve=timestamps
# --reflink=auto and an archive with tar --mode=+w --warning=no-timestamp,
# options of GNU's cp and tar that busybox-w32's do not have.  So this comes
# first among the commands that try a source (unpackCmdHooks), as
# unpackCmd's own do, and takes the sources setup.sh's would: a directory,
# copied under its name less the store hash, and an archive tar reads, which
# busybox's tar tells apart by its magic number whatever the suffix says.  A
# source it does not take is left to the commands after it.
#
# A command that fails is no unpacker that does not know the source, so
# these end the build, naming the source, where setup.sh's next command
# would only report that it does not know how to unpack it.
#
# The prebuilt files of the package's src archive that no build uses, which
# unusedPrebuilt names as the archive names them (ci/unused-prebuilt.json),
# are removed as soon as the archive is unpacked, so that neither the
# package's postUnpack nor setup.sh's chmod of the tree nor a patch reads
# them.  rm fails on a file the archive does not hold, so a list that no
# longer matches its archive stops the build.
unpackWithBusybox() {
  local source="$1"
  local destination

  if [[ -d "$source" ]]; then
    destination="$(stripHash "$source")"

    if [[ -e "$destination" ]]; then
      echo "Cannot copy $source to $destination: destination already exists!"
      echo "Did you specify two \"srcs\" with the same \"name\"?"
      exit 1
    fi

    cp -r "$source" "$destination" || {
      echo "unpack: cp could not copy $source" >&2
      exit 1
    }
    return 0
  fi

  case "$source" in
    *.tar | *.tar.* | *.tgz | *.tbz2 | *.tbz | *.txz)
      tar xf "$source" || {
        echo "unpack: tar could not read $source" >&2
        exit 1
      }
      if [[ "$source" == "${src:-}" ]]; then
        local -a unused
        local file
        concatTo unused unusedPrebuilt
        for file in "${unused[@]}"; do
          rm "$file" || {
            echo "unpack: $source holds no $file, which unusedPrebuilt names" >&2
            exit 1
          }
        done
      fi
      ;;
    *)
      return 1
      ;;
  esac
}

prependToVar unpackCmdHooks unpackWithBusybox
