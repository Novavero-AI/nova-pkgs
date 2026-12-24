#!/usr/bin/env bash
# Run cmd-sh on commands in cmd.exe's language, of the kinds Perl's makefiles
# hold, and compare what each prints and its exit status with cmd.exe's, or with
# the error for what cmd-sh does not know.
#
# Usage: check.sh CMD_SH, in the stdenv
set -uo pipefail

cmd_sh=$1
failed=0
work=$(mktemp -d)
cd "$work" || exit 1

# compare STATUS OUTPUT NAME: with the output and the status of what just ran.
compare() {
  got=${got//$'\r'/}
  if [[ $status == "$1" && $got == "$2" ]]; then
    echo "ok    $3"
  else
    echo "FAIL  $3: wanted status $1 and '$2', and got $status and '$got'"
    failed=1
  fi
}

# expect STATUS OUTPUT COMMAND: COMMAND, given as make gives it, one argument.
expect() {
  got=$("$cmd_sh" /c "$3" 2>&1)
  status=$?
  compare "$1" "$2" "$3"
}

# stops ERROR COMMAND: COMMAND fails with this error and prints nothing else.
stops() { expect 1 "cmd-sh: $1" "$2"; }

# holds FILE TEXT: what is in a file, each line's end as it is.
holds() {
  got=$(od -An -c "$1")
  status=0
  compare 0 "$(printf '%b' "$2" | od -An -c)" "$1 holds $2"
}

# As a makefile starts it that names its shell and not .SHELLFLAGS.
got=$("$cmd_sh" -c 'echo a& echo b' 2>&1)
status=$?
compare 0 $'a\nb' "-c echo a& echo b"

# What joins commands, and which of them run.
expect 0 $'one\ntwo' 'echo one&& echo two'
expect 0 $'one\ntwo' '@echo one& echo two'
expect 0 $'one\ntwo' 'echo one& sh -c "echo two"'
expect 0 'yes' 'false && echo no || echo yes'
expect 0 'a' 'echo a|| echo b&& echo c'
expect 0 $'a\nc' 'echo a|| echo b& echo c'
expect 0 'c' 'false && echo b|| echo c'
expect 0 'c' 'false & echo c'
expect 0 'a' 'echo a&'
stops 'a command is missing before: ' 'echo a&&'
stops 'a command is missing before: & echo b' 'echo a& & echo b'
stops 'a ) is missing' 'echo a& (echo b'
stops 'a command is missing before: )' '()'
stops 'not understood: echo b' '(echo a) echo b'

# An error of syntax comes before anything runs, and one of a command's own when
# its turn comes.
expect 0 'none' 'if not exist early echo none'
stops 'a ) is missing' 'echo a> early & (echo b'
expect 0 'none' 'if not exist early echo none'
stops "cmd.exe's del is not supported" 'echo a> early & del early'
expect 0 'a ' 'type early'

# The status is the last command's.
expect 3 '' 'exit 3'
expect 3 '' 'exit 3 & echo a'
expect 1 '' 'false'
expect 7 '' 'sh -c "exit 7"'
expect 7 '' '(sh -c "exit 7")'
expect 0 'failed' "\"$cmd_sh\" /c \"exit 256\" || echo failed"
expect 0 '' 'false & cd .'
stops 'exit takes a number' 'exit'

# All that comes after an if's command, up to a group's ), is the if's, and all
# that comes after rem and a blank is text.
expect 0 '' 'if exist none echo a& echo b'
expect 0 '' 'if exist none echo a|| echo b'
expect 0 '' 'if exist none echo a| sort'
expect 0 'c' '(if exist none echo a& echo b)& echo c'
expect 0 $'a\nb' 'if not exist none echo a& echo b'
expect 7 '' 'if not exist none sh -c "exit 7"'
stops 'not understood: else echo b' 'if exist none (echo a) else echo b'
stops 'if without exist is not supported: 1==1 echo a' 'if 1==1 echo a'
echo kept > kept
expect 0 '' 'rem a & echo b'
expect 0 '' 'rem& echo b'
expect 0 '' 'rem a > kept'
expect 0 '' 'rem;a > kept'
expect 0 'kept' 'type kept'
expect 0 'b' 'rem. > made && if exist made echo b'
holds made ''

# ^, quotes and groups.  Outside a group a ) is text.
expect 0 $'#define P(f) "x"\n#undef Q 8' \
  '(echo #define P^(f^) "x"&& echo #undef Q ^8)> out.h && type out.h'
expect 0 'a) b (c)' '(echo a^) b ^(c^))'
expect 0 'a) b (c)' 'echo a) b (c)'
expect 0 '"a & b" & c' 'echo "a & b" ^& c'
expect 0 'a ' 'echo a '
expect 0 '' 'echo.'
expect 0 'a' 'echo,a'
stops "echo off is about cmd.exe's own echo and is not supported" 'echo off'

# A percent sign, unless it names a variable that is set.
export GREETING=hello
expect 0 'hello, 100%% --format=%H%n +%Y%m%d %NONE%' \
  'echo %GREETING%, 100%% --format=%H%n +%Y%m%d %NONE%'
expect 0 '%NONEhello' 'echo %NONE%GREETING%'
stops '%GREETING:, which takes a part of a variable, is not supported' 'echo %GREETING:l=L%'
stops "cmd.exe's %errorlevel% is not supported" 'echo %ERRORLEVEL%'

# A line's end after a backslash, as make leaves it, and another.
expect 0 'one two' $'echo one \\\ntwo'
stops 'more than one line is not supported: echo b' $'echo a\necho b'

# Redirections.
expect 0 $'first \nsecond' 'echo first> log && echo second>> log&& type log'
expect 0 '' 'echo lost 2>&1 >nul'
expect 0 'kept' 'sort < kept'
expect 0 'v8' 'echo v8> log&& type log'
for before in ' ' ',' ';' '=' '""' '(' ')'; do
  expect 0 "a$before" "echo a${before}1> log&& type log"
done
expect 0 'a' 'echo a> a^&b&& type "a&b"'
expect 0 $'a\nthere' 'echo a> log(1).txt&& type log(1).txt&& if exist log(1).txt echo there'
expect 0 'a' '(echo a> log(2)&& type log(2'
expect 0 'a,b' 'echo a> log,b&& type log'
expect 0 $'cmd-sh: cannot open none\nb' 'sort > log < none & echo b'
expect 0 $'cmd-sh: cannot open none\\log\nb' 'echo a> none\log & echo b'
stops 'cannot open none\log' 'echo a> none\log && echo b'
stops 'a redirection of 8 is not supported' 'echo #undef Q 8> log'
stops 'two redirections of 1 are not supported' 'echo a> log > kept'
stops 'a command is missing beside a redirection' '> log'

# What a program appends, one after another, with its errors, and while a
# command around it has the file open.
expect 0 $'first\nsecond\nthird' \
  'sh -c "echo first"> log & sh -c "echo second">> log & sh -c "echo third">> log & type log'
expect 0 $'first\nsecond\nthird' \
  'echo first> log& sh -c "echo second; echo third >&2">> log 2>&1 & type log'
expect 0 $'first\nsecond\nthird' \
  'echo first> log& (sh -c "echo second">> log & sh -c "echo third")>> log & type log'

# A pipe.  sort is PATH's, which knows -r, and not Windows' own.  Each side is a
# line of its own, and leaves no file behind.
expect 0 $'b\na' '(echo a&& echo b)| sort -r'
expect 0 $'b\na' '(echo a& echo b)| sort | sort -r'
expect 7 '' 'echo a| sh -c "exit 7"'
expect 0 '' 'sh -c "exit 7" | sort'
mkdir temporary inside
expect 0 'out' 'set TEMP=temporary& set TMP=temporary& cd inside | exit 3 & if exist inside echo out'
got=$(ls temporary)
status=0
compare 0 '' 'what is left of a pipe'
twice='a ^ or a %NAME% left beside a |, which cmd.exe reads twice, is not supported'
stops "$twice" 'echo a ^& b| sort'
export NESTED=%GREETING%
expect 0 '%GREETING%' 'echo %NESTED%'
stops "$twice" 'echo %NESTED%| sort'

# A side whose reader has ended ends too.  timeout is for one that does not, and
# leaves it running, with which $(...) would wait for it.
timeout 60 "$cmd_sh" /c 'yes| exit 3' > endless 2>&1
status=$?
got=$(cat endless)
compare 3 '' 'yes| exit 3'

# Directories.
expect 0 '' 'if not exist "a\b c" mkdir "a\b c"'
expect 0 'there' 'if exist "a\b c" echo there'
expect 0 'there' 'if exist a\b* echo there'
expect 0 '' 'if exist "a\none" echo there'
stops 'a is there already' 'mkdir a'
stops 'kept is there already' 'mkdir kept'
stops 'cannot make the directory kept: error 183' 'mkdir kept\x && echo made'
stops 'mkdir /c is not supported' 'mkdir a/c'
for between in ',' ';' '='; do
  stops "mkdir: a $between outside quotes is not supported" "mkdir n${between}m"
done
stops 'mkdir: a , outside quotes is not supported' 'mkdir,n'
expect 0 'there' 'mkdir "n,m"&& if exist "n,m" echo there'
expect 0 'there' 'cd a && if exist "b c" echo there'
stops 'cannot enter none' 'cd none && echo there'
stops 'cd to another drive is not supported' 'cd A:\a'

# copy.  What is read-only stays, and nothing is copied where nothing is there.
expect 0 'kept' 'copy kept a\x.txt && copy a\x.txt "a\b c" && type "a\b c\x.txt"'
echo old > locked
chmod a-w locked
stops 'cannot copy kept to locked: error 5' 'copy kept locked && echo copied'
expect 0 'old' 'type locked'
expect 0 'new' 'copy locked open && echo new> open&& type open'
stops 'cannot copy none to x: error 2' 'copy none x && echo copied'
stops 'copy takes one file and where to copy it' 'copy *.txt a'

# xcopy.  With /d what is newer stays, and with /r what is read-only does not.
mkdir -p tree/sub
echo top > tree/t.txt
echo sub > tree/sub/s.txt
expect 0 $'top\nsub' \
  'xcopy /f /r /i /e /d /y tree copied\*.* && type copied\t.txt && type copied\sub\s.txt'
expect 0 'top' 'xcopy /f /r /i /d /y tree\*.* flat\\*.* && type flat\t.txt && if exist flat\sub echo sub'
echo newer > flat/t.txt
touch -d '2001-01-01 00:00' tree/t.txt
expect 0 'newer' 'xcopy /f /r /i /d /y tree\t.txt flat && type flat\t.txt'
expect 0 'top' 'xcopy /f /r /i /y tree\t.txt flat && type flat\t.txt'
echo same age > flat/t.txt
touch -r tree/t.txt flat/t.txt
expect 0 'same age' 'xcopy /f /r /i /d /y tree\t.txt flat && type flat\t.txt'
echo old > flat/t.txt
chmod a-w flat/t.txt
stops 'cannot copy tree\t.txt to flat\t.txt: error 5' 'xcopy /i /y tree\t.txt flat'
expect 0 'top' 'xcopy /r /i /y tree\t.txt flat && type flat\t.txt'
expect 0 'sub' 'xcopy /e /i /y tree\*.* trees\ && type trees\sub\s.txt'
stops 'xcopy /e: tree\in\ is in what it would copy' 'xcopy /e /i /y tree tree\in\*.*'
stops 'xcopy /e takes a directory and not tree\*.txt' 'xcopy /e /i /y tree\*.txt flat'
stops 'xcopy: there is no file none' 'xcopy /i /y none flat'
stops 'xcopy: new is no directory, and one to make ends with a backslash' 'xcopy /i /y tree\t.txt new'

# A hidden file is passed over, and a name that the code page does not have is not
# taken for a pattern.
mkdir hidden wide
echo hidden > hidden/h.txt
cat > names.c << 'END'
#include <stdio.h>
#include <windows.h>
int main(void) {
  return !SetFileAttributesA("hidden\\h.txt", FILE_ATTRIBUTE_HIDDEN) || fclose(_wfopen(L"wide\\\x4e2d", L"w"));
}
END
gcc names.c -o names.exe && ./names.exe || failed=1
stops 'xcopy: there is no file hidden' 'xcopy /i /y hidden flat'
stops 'a character is outside the code page: ?' 'xcopy /i /y wide flat'

# type prints bytes as they are.
printf 'a\nb\032c\r\n' > bytes
"$cmd_sh" /c 'type bytes' > printed
holds printed 'a\nb\032c\r\n'
stops 'type: cannot open none' 'type none && echo typed'

# What cannot be written: file 1 is open for reading alone.
for command in 'echo a' 'type kept'; do
  got=$("$cmd_sh" /c "$command" 2>&1 1< kept)
  status=$?
  compare 1 'cmd-sh: cannot write the output' "$command, where it cannot be written"
done

# Without a standard stream it has NUL, also for what it starts.
got=$("$cmd_sh" /c 'echo a> log&& sh -c "echo b">> log' 2>&1 >&-)
status=$?
compare 0 '' 'without an output'
expect 0 $'a\nb' 'type log'

# shellcheck disable=SC2016
expect 0 'hello you' 'set GREETING=hello you&& sh -c "echo $GREETING"'
# shellcheck disable=SC2016
expect 0 'none' 'set GREETING=&& sh -c "echo ${GREETING-none}"'
stops 'set /a N=1 is not supported: it takes NAME=VALUE' 'set /a N=1'

# cmd.exe's other commands and switches, and batch files, which only it runs.
stops "cmd.exe's rmdir is not supported" 'rmdir /s /q a'
stops "cmd.exe's del is not supported" 'del kept'
stops 'copy /b is not supported' 'copy /b kept x'
expect 0 $'kept\nthere' 'type kept && if exist "a\b c" echo there'
echo 'exit 0' > run.bat
stops '.\run.bat is a batch file, which only cmd.exe runs' '.\run.bat & echo ran'
expect 1 'cmd-sh: there is no program no-such-program' 'no-such-program'
expect 0 $'cmd-sh: there is no program no-such-program\na' 'no-such-program & echo a'

# As perl gives a command: what is left of the line, where a command with a
# blank and no quotes has a pair of them around it.  Bash puts the same pair
# around a word with a blank.
#
# expect_perl OUTPUT WORD...: the command of these words.
expect_perl() {
  local wanted=$1
  shift
  got=$("$cmd_sh" /x/d/c "$@" 2>&1)
  status=$?
  compare 0 "$wanted" "/x/d/c $*"
}

expect_perl 'hello %NONE% 100%%' echo %GREETING% %NONE% 100%%
expect_perl 'one two' 'echo one two'
expect_perl $'b\na' '(echo a& echo b)| sort -r'
expect_perl '' ''

# A program whose path has a blank, alone and with an argument that has one.
cp "$cmd_sh" 'a\b c\again.exe'
cp "$(type -P sort)" 'a\b c\sort.exe'
expect 0 'one' '"a\b c\again.exe" /c "echo one"| "a\b c\sort.exe"'
expect_perl 'one two' 'a\b c\again.exe' /c 'echo one two'
got=$("$cmd_sh" /x/d/c 'a\b c\again.exe' 2>&1)
[[ $got == 'cmd-sh: usage: '* ]] || {
  echo "FAIL  a program in quotes, alone: got '$got'"
  failed=1
}

got=$("$cmd_sh" /c cd)
got=${got//\\//}
[[ ${got%$'\r'} == [A-Z]:/*/"${work##*[/\\]}" ]] || {
  echo "FAIL  cd: got '$got', and the working directory is $work"
  failed=1
}

exit "$failed"
