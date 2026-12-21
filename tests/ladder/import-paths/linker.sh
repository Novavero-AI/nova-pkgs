# shellcheck shell=bash
# What the linker does with --dllpath-size and with two import descriptors
# that name a DLL by one string, for tests/ladder/import-paths.nix's linker.
# Writes linker.txt, a line for each case, once every case holds.
set -euo pipefail

fail() {
  echo "linker.sh: $*" >&2
  exit 1
}

echo 'int main (void) { return 0; }' > empty.c

gcc -o largest.exe empty.c -Wl,--dllpath-size=65536
"$DLLPATH" --list largest.exe > largest.txt
grep -q "$(printf '^section\t3\t65536$')" largest.txt || fail "no slots of 65536 bytes: $(cat largest.txt)"
./largest.exe || fail "a program with slots of 65536 bytes does not run"
echo "slots of 65536 bytes" > linker.txt

if gcc -o larger.exe empty.c -Wl,--dllpath-size=65537 2> larger.txt; then
  fail "slots of 65537 bytes were linked"
fi
grep -q -- 'invalid --dllpath-size: 65537' larger.txt || fail "$(cat larger.txt)"
echo "no slots of 65537 bytes" >> linker.txt

# A variable of a DLL used with no dllimport is auto-imported.  Without
# version 2's runtime pseudo relocations, ld makes a second descriptor for
# the DLL, which names it by the first one's string.
echo '__declspec (dllexport) int counter = 7;' > counter.c
printf '%s\n' 'extern int counter;' 'int main (void) { return counter == 7 ? 0 : 1; }' > uses.c
gcc -shared -o counter.dll counter.c
gcc -o uses.exe uses.c counter.dll
./uses.exe || fail "a program with an auto-imported variable does not run"
"$DLLPATH" --list uses.exe > /dev/null
echo "an auto-imported variable" >> linker.txt
if gcc -o shared.exe uses.c counter.dll -Wl,--disable-runtime-pseudo-reloc 2> shared.txt; then
  fail "two descriptors that name counter.dll by one string were linked"
fi
grep -q 'more than one import descriptor' shared.txt || fail "$(cat shared.txt)"
echo "no two descriptors with one slot" >> linker.txt
