# shellcheck shell=bash
# The checks of the stdenv's tools with names that are not ASCII: a Cyrillic
# word, which code page 1252 cannot hold, and a French letter, which it can.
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

chmod -R u+w copy
check "chmod -R finds the files" 0 $?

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

exit "$failed"
