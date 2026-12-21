# shellcheck shell=sh
# The check dllpath's build runs after its tests: that the linker the
# bootstrap stdenv links with, binutils-native-x86_64's ld, writes the
# .dllpath section in the format this dllpath reads, and that a program it
# links loads its DLLs from the paths dllpath writes.  A change to either
# side that breaks the other fails this build, not only the ladder's.
#
# check.exe imports hello.dll at load time and greet.dll delay-loaded
# (dlltool's delay import library and mingw-w64's __delayLoadHelper2), and
# is linked with --enable-dllpath-section.  The check:
#
#   1. lists its slots: version 3, 301 bytes, a slot for each DLL
#   2. writes the DLLs' paths, in a directory of their own, and runs the
#      program from a directory with no DLL and no PATH to one
#   3. strips a copy with --strip-all and lists it again: strip keeps the
#      section and the slots
#   4. reverts both, which gives back the linked file byte for byte
#   5. has a program load a DLL from the longest path dllpath writes, 259
#      bytes and a NUL, and dllpath refuse a path of one byte more
#
# Run by the build phase with busybox's sh, in the build directory, with
# $DLLTOOL naming binutils-native-x86_64's dlltool and $STRIP its strip.
set -e

check=$1
dllpath=$PWD/dllpath.exe
work=$PWD/dllpath-check
mkdir -p "$work/dll" "$work/empty"
cd "$work"

gcc -shared -o dll/hello.dll "$check/hello.c" -Wl,--out-implib,libhello.dll.a
gcc -shared -o dll/greet.dll "$check/greet.c"
"$DLLTOOL" --input-def "$check/greet.def" --dllname greet.dll \
  --output-delaylib libgreet.delay.a
gcc -o check.exe "$check/main.c" -L. -lhello -lgreet.delay \
  -Wl,--enable-dllpath-section
cp check.exe linked.exe

fail() {
  echo "dllpath check: $*" >&2
  exit 1
}

"$dllpath" --list check.exe > listing.txt
grep -q "$(printf '^section\t3\t301$')" listing.txt \
  || fail "no .dllpath section of version 3 with 301-byte slots: $(cat listing.txt)"
for line in 'static\tslot\thello.dll\thello.dll' 'delayed\tslot\tgreet.dll\tgreet.dll' \
  'static\tslot\tKERNEL32.dll\tKERNEL32.dll'; do
  grep -q "$(printf '^%b$' "$line")" listing.txt \
    || fail "no slot $line: $(cat listing.txt)"
done

"$dllpath" --replace hello.dll "$work/dll/hello.dll" \
  --replace greet.dll "$work/dll/greet.dll" check.exe
printed=$(cd empty && PATH="" ../check.exe | tr -d '\r')
[ "$printed" = "hello greet" ] || fail "check.exe printed: $printed"

cp check.exe stripped.exe
"$STRIP" --strip-all stripped.exe
"$dllpath" --list check.exe > written.txt
"$dllpath" --list stripped.exe > stripped.txt \
  || fail "dllpath cannot read the stripped file"
cmp written.txt stripped.txt \
  || fail "strip changed the slots: $(cat stripped.txt)"
printed=$(cd empty && PATH="" ../stripped.exe | tr -d '\r')
[ "$printed" = "hello greet" ] || fail "the stripped check.exe printed: $printed"

"$dllpath" --revert hello.dll --revert greet.dll check.exe
cmp check.exe linked.exe || fail "reverting did not give back the linked file"

# A directory's own path is at most 247 bytes, so the name takes up the rest.
name=limit-0123456789-0123456789-0123456789.dll
gcc -shared -o "$name" "$check/greet.c" -Wl,--out-implib,liblimit.dll.a
echo 'const char *greet (void); int main (void) { return greet ()[0] != 103; }' > limit.c
gcc -o limit.exe limit.c -L. -llimit -Wl,--enable-dllpath-section
length=$((259 - ${#work} - 2 - ${#name}))
[ "$length" -gt 0 ] || fail "$work is too long for a path of 259 bytes with a directory in it"
directory=$work/$(printf "%${length}s" "" | tr " " d)
mkdir "$directory"
cp "$name" "$directory/"
if "$dllpath" --replace "$name" "${directory}d/$name" limit.exe 2> limit.txt; then
  fail "dllpath wrote a path of 260 bytes, with which the loader's limit is passed"
fi
grep -q "past the loader" limit.txt || fail "dllpath refused a path of 260 bytes with: $(cat limit.txt)"
"$dllpath" --replace "$name" "$directory/$name" limit.exe
rm "$name"
(cd empty && PATH="" ../limit.exe) || fail "a DLL at a path of 259 bytes did not load"
echo "dllpath check: passed"
