# shellcheck shell=bash
# The builder of default.nix's tools: bash, busybox-w32's applets and make in
# one directory, the applets and make each with a manifest beside it, under the
# program's name and .manifest.  Run by bash.
#
# The three read file names, arguments and the environment through Windows'
# byte interfaces, which give them in the system's code page, 1252 on most
# hosts, unless the program's manifest names UTF-8.  Without it tar writes an
# archive's UTF-8 names as other names, and a program that takes names as
# Windows holds them, or as UTF-8, does not find the file.
#
# All three have it or none may: a program in one code page garbles what one
# in another hands it.  bash.exe holds its own.  Windows looks for the manifest
# beside the name a program is started by, so each link to busybox.exe needs one.
#
# The manifest of bash and the applets, utf-8-long-paths.manifest, also lets
# them open long paths, a directory's of 248 characters or more and a file's
# of 260 or more, which Windows allows a program that asks for it where the
# machine's LongPathsEnabled setting is on.  make's does not, since make
# crashes at such a path once Windows allows it, and otherwise reports the
# file as missing.  busybox lists a directory only where the path it is given
# is at most 257 characters long, and no setting lets a program be started in
# a directory whose path has 259 or more.
#
# The builder's environment sets out, applets, bash, make, manifest and
# longPathsManifest.
# shellcheck disable=SC2154
export PATH=$applets/bin

mkdir -p "$out/bin"
cp "$applets/bin/busybox.exe" "$out/bin/busybox.exe"
for applet in "$applets"/bin/*.exe; do
  name=${applet##*[/\\]}
  case $name in
    # bash is bash and not busybox's ash.
    busybox.exe | bash.exe) ;;
    *) ln -s busybox.exe "$out/bin/$name" ;;
  esac
done
for program in "$out"/bin/*.exe; do
  cp "$longPathsManifest" "$program.manifest"
done

# Copies, since bash starts itself again by its own path for a subshell.
cp "$bash/bin/bash.exe" "$out/bin/bash.exe"
cp "$make/bin/make.exe" "$out/bin/make.exe"
cp "$manifest" "$out/bin/make.exe.manifest"
