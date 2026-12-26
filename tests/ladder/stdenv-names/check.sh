# shellcheck shell=bash
# The checks of the stdenv's tools with names that are not ASCII: a Cyrillic
# word, which code page 1252 cannot hold, and a French letter, which it can;
# and with a long path.
# tree.tar.gz.base64 is an archive GNU tar wrote of a directory, tree, with a
# file named for each.  names.exe prints what Windows holds.
failed=0
cyrillic=$'\321\202\320\265\321\201\321\202'
french=$'\303\251'
cyrillicUnits="0442 0435 0441 0442"
frenchUnits="00e9"
suffixUnits="002e 0074 0078 0074"
files=$(printf '%s\n' "$frenchUnits $suffixUnits" "$cyrillicUnits $suffixUnits")
words=$(printf '%s\n' "$frenchUnits" "$cyrillicUnits")

# check WHAT EXPECTED ACTUAL
check() {
  if [[ "$2" == "$3" ]]; then
    echo "ok    $1"
  else
    printf 'FAIL  %s\nexpected:\n%s\nactual:\n%s\n' "$1" "$2" "$3"
    failed=1
  fi
}

gcc -o names.exe names.c -lshell32
base64 -d tree.tar.gz.base64 > tree.tar.gz

tar xf tree.tar.gz
check "tar writes an archive's names" "$files" "$(./names.exe files tree | sort)"

cp -r tree copy
check "cp -r keeps the names" "$files" "$(./names.exe files copy | sort)"

status=0
chmod -R u+w copy || status=$?
check "chmod -R finds the files" 0 "$status"

mkdir globbed
for file in tree/*.txt; do
  cp "$file" globbed/
done
check "a pattern of bash's gives names cp finds" "$files" "$(./names.exe files globbed | sort)"

mkdir written
: > "written/$cyrillic.txt"
: > "written/$french.txt"
check "bash's redirection writes the names" "$files" "$(./names.exe files written | sort)"

check "bash hands a program its arguments" "$words" "$(./names.exe words "$french" "$cyrillic")"
check "bash hands busybox its arguments" "$french $cyrillic" "$(busybox echo "$french" "$cyrillic")"
check "a program reads the environment bash gives it" "$cyrillic" "$(WORD=$cyrillic printenv WORD)"
check "sed reads a script" "$cyrillic" "$(echo x | sed "s/x/$cyrillic/")"

printf 'plain:\n\t@./names.exe words %s %s\nshell:\n\t@./names.exe words "%s" "%s" | cat\n' \
  "$french" "$cyrillic" "$french" "$cyrillic" > names.mk
check "make hands a program a recipe's words" "$words" "$(make -s -f names.mk plain)"
check "make hands bash a recipe's line" "$words" "$(make -s -f names.mk shell)"

rm copy/*.txt
check "rm finds the files" "" "$(./names.exe files copy)"

# Windows opens a file whose path, from the drive on, has 260 characters or
# more only for a program that asks for it, on a machine that allows it.  From
# the build's directory on the paths are shorter, since busybox lists no
# directory whose path, as it is given it, is longer than 257.
if [[ "$(./names.exe long paths)" == 1 ]]; then
  part=$(printf '%0100d' 0)
  deep=$part/$part
  whole=$PWD/long/$deep/file
  check "the path is a long one" 1 "$((${#whole} >= 260))"
  mkdir -p "long/$deep"
  echo found > "long/$deep/file"
  check "bash writes and reads a file at a long path" found "$(< "long/$deep/file")"
  check "a pattern finds a file in a long directory" "long/$deep/file" "$(echo "long/$deep"/*)"
  cp -r long longer
  check "cp -r copies a long path" found "$(cat "longer/$deep/file")"
  tar cf long.tar long
  mkdir unpacked
  tar xf long.tar -C unpacked
  check "tar writes a long path" found "$(cat "unpacked/long/$deep/file")"
  status=0
  chmod -R u+w longer || status=$?
  check "chmod -R finds a long path" 0 "$status"
  printf 'found: long/%s/file\n\t@cat $<\n' "$deep" > long.mk
  status=0
  make -s -f long.mk found > /dev/null 2>&1 || status=$?
  check "make fails at a long path and does not crash" 2 "$status"
  rm -rf long longer unpacked
  check "rm -rf removes a long path" "" "$(ls -d long longer unpacked 2> /dev/null)"
else
  echo "skip  the long path, since LongPathsEnabled is not on"
fi

exit "$failed"
