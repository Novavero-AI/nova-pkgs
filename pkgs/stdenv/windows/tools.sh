# shellcheck shell=bash
# The builder of default.nix's tools: bash, busybox-w32's applets and make in
# one directory, each with utf-8.manifest beside it, under the program's name
# and .manifest.  Run by bash.
#
# The three read file names, arguments and the environment through Windows'
# byte interfaces, which give them in the system's code page, 1252 on most
# hosts, unless the program's manifest names UTF-8.  Without it tar writes an
# archive's UTF-8 names as other names, and a program that takes names as
# Windows holds them, or as UTF-8, does not find the file.
#
# All three have it or none may: a program in one code page garbles what one
# in another hands it.  Windows looks for the manifest beside the name a
# program is started by, so each link to busybox.exe needs its own.
#
# The builder's environment sets out, applets, bash, make and manifest.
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
# Copies, since bash starts itself again by its own path for a subshell.
cp "$bash/bin/bash.exe" "$out/bin/bash.exe"
cp "$make/bin/make.exe" "$out/bin/make.exe"

for program in "$out"/bin/*.exe; do
  cp "$manifest" "$program.manifest"
done
