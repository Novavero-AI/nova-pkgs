# What the package set's bash runs, as tests/ladder/bash.nix's checks run
# it: the builder is bash itself, with this script, and writes one line for
# each thing checked to $out, which CI compares with
# tests/ladder/bash-checks-answer.txt.  It stops at the first command that
# fails unexpectedly, under set -e with inherit_errexit, and so writes
# fewer lines.
#
# PATH is two store directories spelled as the builder spells them, with
# drive letters, joined with `:'.  The first is probe's, which holds the
# programs probe, names and fork-probe.  The second is scripts',
# which holds a #! script whose interpreter is this bash and one whose
# interpreter is probe.
#
# Where a POSIX shell forks, this bash starts a copy of itself.  The checks
# between the programs and fork-probe each need one, and write a line only
# when the copy has the shell's variables, functions, traps and descriptors.
# What the copies write themselves goes to the same file, through the
# descriptor they share.

# The builder's environment sets out, probe, scripts, make, GNU make's
# program, shell, this bash's program, and ls, busybox's.
# shellcheck disable=SC2154

# A change a copy makes to a variable stays in the copy, which the checks read
# back.
# shellcheck disable=SC2030,SC2031

# A script in single quotes is for the shell that runs it to expand.
# shellcheck disable=SC2016

# The regex checks match literal strings, and a match of a literal is what
# they check.
# shellcheck disable=SC2050,SC2319

set -eu
shopt -s inherit_errexit

exec > "$out"

PATH="$probe\\bin:$scripts\\bin"

# Functions, positional parameters and a nameref.
set_through () {
  local -n target=$1
  # shellcheck disable=SC2034 # target is a nameref
  target=$2
}
value=before
set_through value after
echo "function and local -n: $value"

# Indexed and associative arrays.
words=(alpha beta gamma)
echo "array: ${#words[@]} elements, the second ${words[1]}"
declare -A colours=([sky]=blue [grass]=green)
echo "associative array: sky ${colours[sky]}, grass ${colours[grass]}, ${#colours[@]} keys"

if shopt -q inherit_errexit; then
  echo "shopt: inherit_errexit is on"
fi

# A program found on PATH: its arguments as it reads them back, its
# output to a file, and its exit status.
status=0
# shellcheck disable=SC1003 # the backslashes are the argument
probe args 3 plain "two words" 'a "quote"' 'back\slash\' '' > probe.out || status=$?
echo "probe exited $status"
while IFS= read -r line; do
  echo "probe read $line"
done < probe.out

# Writing, appending, and reading a file as a program's standard input.
probe args 0 first > lines.txt
probe args 0 second >> lines.txt
probe cat < lines.txt > copy.txt
while IFS= read -r line; do
  echo "probe cat copied $line"
done < copy.txt

# /dev/null takes a program's output.
probe args 0 discarded > /dev/null
echo "/dev/null took probe's output"

# A #! script found on PATH, and its exit status.
status=0
greet > greet.out || status=$?
read -r line < greet.out
echo "greet printed: $line"
echo "greet exited $status"

# A #! script whose interpreter is another program, which reads the
# script's standard input: `probe cat SCRIPT'.
relay < lines.txt > relay.out
while IFS= read -r line; do
  echo "relay copied $line"
done < relay.out

# A command PATH does not hold.
status=0
no-such-command 2> /dev/null || status=$?
echo "no-such-command exited $status"

# Windows ignores the case of a variable's name and calls its search path Path,
# as cmd.exe passes it on: a shell reads that as PATH, unless it has PATH too.
( export Path="$PATH"; unset PATH; "$shell" -c 'probe args 0 "found with Path"; echo "Path is ${Path-unset}"' )
( export Path=elsewhere; "$shell" -c 'probe args 0 "found with PATH"; echo "Path is ${Path-unset}"' )

# A program that cannot be started gives 127 if its file is not there and 126
# for any other reason.  Under set -e the status decides whether the shell goes
# on, as any command's does: in a condition it does, and an ERR trap runs where
# the shell ends.
start () {
  set -e
  trap 'echo "ERR trap $?"' ERR
  if "$@"; then echo started; else echo "if $?"; fi
  while "$@"; do echo started; done
  ! "$@"
  "$@" && echo started
  "$@" || echo "or $?, PIPESTATUS ${PIPESTATUS[*]}"
  echo "substitution $("$@" || echo "$?")"
  "$@" | probe cat
  echo "pipeline ${PIPESTATUS[*]}"
  "$@" &
  wait "$!" || echo "background $?"
  "$@"
  echo "went on"
}
show_start () {
  local label=$1 got status=0
  shift
  start "$@" > start.out 2> start.err &
  wait "$!" || status=$?
  got=$(< start.out)
  echo "$label: ${got//$'\n'/, }, exited $status"
}
printf '\1\0\2' > no-program
printf '#!/no/such/interpreter\necho started\n' > no-interpreter
printf '#!/no/such/interpreter\r\necho started\r\n' > crlf-interpreter
printf -v long_name '%0300d' 0
printf -v long_argument '%02000000d' 0
show_start "a missing file" ./no-such-program
show_start "a folder" "$PWD"
show_start "a file that is no program" ./no-program
show_start "a script whose interpreter is missing" ./no-interpreter
while IFS= read -r line; do
  echo "the error: ${line#*: }"
  break
done < start.err
show_start "a script whose #! line ends in CR LF" ./crlf-interpreter
IFS= read -r line < start.err
echo "the error: ${line#*: }"
show_start "a name too long" "./$long_name"
show_start "an argument too long" probe args 0 "$long_argument"
show_start "a command there is none of" no-such-command
status=0
"$shell" -c 'set -e; ./no-such-program || echo "the shell goes on"; ./no-such-program; echo "went on"' 2> start.err || status=$?
echo "a script that ends with a missing file exited $status"
got=
probe args 0 2> start.err < no-such-file || got="$? ${PIPESTATUS[*]}"
echo "a redirection that fails: status and PIPESTATUS [$got]"

# The shell waits for a program whose redirections hold a substitution, as it
# does for any other: it has the program's exit status, and what the program
# wrote is there.  The program takes a while to write its file.
slow='for ((i = 0; i < 20000; i++)); do :; done; echo written > slow.txt; exit 3'
give () { echo "$1"; }
show_slow () {
  echo "a redirection with $1: status and PIPESTATUS [$2], the file says [$(< slow.txt)]"
  : > slow.txt
}
: > slow.txt
got=; "$shell" -c "$slow" > "$(give slow.out)" || got="$? ${PIPESTATUS[*]}"
show_slow "a command substitution" "$got"
got=; "$shell" -c "$slow" < <(give input) || got="$? ${PIPESTATUS[*]}"
show_slow "a process substitution to read" "$got"
got=; "$shell" -c "$slow" > >(probe cat > slow.out) || got="$? ${PIPESTATUS[*]}"
show_slow "a process substitution to write" "$got"
got=; "$shell" -c "$slow" <<< "$(give input)" || got="$? ${PIPESTATUS[*]}"
show_slow "a here-string's substitution" "$got"
got=; "$shell" -c "$slow" << END || got="$? ${PIPESTATUS[*]}"
$(give input)
END
show_slow "a here-document's substitution" "$got"
got=; captured=$("$shell" -c "$slow" 2> "$(give slow.out)") || got=$?
show_slow "a substitution, inside a substitution$captured" "$got"
{ "$shell" -c "$slow" > "$(give slow.out)"; } &
got=; wait "$!" || got=$?
show_slow "a substitution, in the background" "$got"
( set -e; "$shell" -c "$slow" > "$(give slow.out)"; echo "set -e went on" ) &
got=; wait "$!" || got=$?
show_slow "a substitution, under set -e" "$got"
got=; "$shell" -c "$slow" 2> /dev/null < "$(give no-such-file)" || got="$? ${PIPESTATUS[*]}"
show_slow "a substitution that names no file" "${got%% *}"
{ exit 4; } &
job=$!
probe args 0 > >(probe cat)
if [[ $! == "$job" ]]; then
  echo "a redirection with a process substitution: \$! is still the background job"
fi

# A configure script autoconf writes adds a line to confdefs.h with a
# here-document that holds a substitution, and reads the file next.
absent=0
for ((count = 0; count < 100; count++)); do
  : > confdefs.h
  # shellcheck disable=SC2006
  probe cat >> confdefs.h << _ACEOF
#define `give "HAVE_HEADER_$count"` 1
_ACEOF
  line=
  read -r line < confdefs.h || :
  [[ $line == "#define HAVE_HEADER_$count 1" ]] || absent=$((absent + 1))
done
echo "confdefs.h: a line just added was missing $absent times of 100"

# The redirections of a program are made as in a child of the shell: an error
# while they are expanded ends the command and not the shell, and a variable
# they set stays as it was.
show_script () {
  local label=$1 got status=0
  shift
  got=$("$shell" -c "$@" 2> script.err) || status=$?
  echo "$label: ${got//$'\n'/, }, exited $status"
}
show_script "an unset name under set -u" 'set -u; probe args 0 > "$none"; echo "went on after $?"'
show_script "an unset parameter under set -u" 'set -u; probe args 0 > "$1"; echo "went on after $?"'
show_script "an unset name under set -eu, in a condition" 'set -eu; if probe args 0 <<< "$none"; then echo yes; else echo no; fi'
show_script "an unset name under set -eu" 'set -eu; probe args 0 > "$none"; echo "went on"'
show_script "an unset name in a here-document" $'set -u; probe args 0 << END\n$none\nEND\necho "went on after $?"'
show_script "a name that must be set" 'probe args 0 > "${none:?is not set}"; echo "went on after $?"'
show_script "a division by zero" 'probe args 0 > "$((1 / 0))"; echo "went on after $?"'
show_script "a bad substitution" 'probe args 0 > "${bad subst}"; echo "went on after $?"'
show_script "a pattern failglob refuses" 'shopt -s failglob; probe args 0 < no-such-*; echo "went on after $?"'
show_script "an unset name in a function, with an EXIT trap" 'set -u; trap '\''echo "EXIT $?"'\'' EXIT; f () { probe args 0 > "$none"; echo "in f after $?"; }; f'
number=0
# shellcheck disable=SC2257 # that the shell does not see the change is checked
probe args 0 > "number.$((number++))"
probe args 0 <<< "${assigned:=value}"
probe args 0 {descriptor}> number.txt
echo "a program's redirections left number=$number assigned=${assigned-unset} descriptor=${descriptor-unset}"
for ((count = 0; count < 20; count++)); do probe args 0 {descriptor}> number.txt; done
exec {first_free}> number.txt
exec {first_free}>&-
echo "after 20 programs with a {descriptor}, the first free one is $first_free"
# One past the last descriptor that a copy or a program can be given is refused.
show_script "the last descriptor" 'exec 2047> last.txt; (echo "a copy has 2047" >&2047); echo "$(< last.txt)"; exec 2048> past.txt || echo "2048 is refused"'
# shellcheck disable=SC2034 # the redirections read these
name=named list=(first second)
set -- parameter
probe args 0 1 > "$name.1"; probe args 0 2 > "${name}.2"; probe args 0 3 > "$1.3"; probe args 0 4 > "${name%d}.4"
probe args 0 5 > "${list[1]}.5"; probe args 0 6 > "$name.6" 2>&1
echo "files named by variables: $(< named.1) $(< named.2) $(< parameter.3) $(< name.4) $(< second.5) $(< named.6)"
probe cat << END
here-document: $name, ${name}, \$name, $1, ${#name}, ${list[1]}
END

# A program that a signal ends is one to the shell that started a copy in the
# program's place, which says so as it does of a program of its own.  The
# status is Windows' for an access violation, which bash reads as SIGSEGV.
crash='probe args -1073741819'
for command in "$crash" "$crash > \"\${none:-crash.txt}\"" ": | $crash" "$crash | probe args 0" \
  "( $crash )" "( exec $crash )" "\"\$0\" -c '$crash'"; do
  got=$("$shell" -c "$command; echo \"gave \$? and \${PIPESTATUS[*]}\"" "$shell" 2>&1)
  echo "$command: ${got//$'\n'/, }"
done
# Ctrl+C reaches the shell itself, so a program that ended by it, which this
# status says, does not end the script.
show_script "a program ended by Ctrl+C in a pipeline" ': | probe args -1073741510; echo "went on after $?"'

# time gives seconds: for a loop of half a second, no less than the loop saw go
# by and no more than went by around it, within the ticks of the clock.  The loop
# starts no copy of the shell, which could take time of a second processor.
milliseconds () { echo "$((10#${1/[.,]/} / 1000))"; }
clock_slack=50
TIMEFORMAT='%R000 %U000 %S000'
before=$EPOCHREALTIME
{
  time {
    first=$EPOCHREALTIME
    while ((${EPOCHREALTIME/[.,]/} - ${first/[.,]/} < 500000)); do :; done
    last=$EPOCHREALTIME
  }
} 2> time.txt
after=$EPOCHREALTIME
unset TIMEFORMAT
read -r real user system < time.txt
inside=$(($(milliseconds "$last") - $(milliseconds "$first")))
around=$(($(milliseconds "$after") - $(milliseconds "$before")))
real=$(milliseconds "$real")
cpu=$(($(milliseconds "$user") + $(milliseconds "$system")))
if ((real >= inside - clock_slack && real <= around + clock_slack && cpu <= around + clock_slack)); then
  echo "time gives the seconds that went by"
else
  echo "time gave $real ms and $cpu ms of the processor for $inside to $around ms"
fi

# The errors of builtins, and the shell's own for a command that PATH does not
# hold, go where stderr is redirected, each line in its place among the lines
# of output.  The script's name and the line's number are left out.
show_messages () {
  local line error='.*: line [0-9]+: (.*)'
  while IFS= read -r line; do
    if [[ $line =~ $error ]]; then
      line="error: ${BASH_REMATCH[1]}"
    fi
    echo "$1: $line"
  done
}
enter_no_folder () { cd no-such-folder; }
cd no-such-folder 2> errors.txt || :
show_messages "cd" < errors.txt
printf 'number %d\n' none > numbers.txt 2> errors.txt || :
show_messages "printf" < errors.txt
kill none 2> errors.txt || :
show_messages "kill" < errors.txt
no-such-command 2> errors.txt || :
show_messages "a command there is none of" < errors.txt
enter_no_folder 2> errors.txt || :
show_messages "a function" < errors.txt
( cd no-such-folder ) 2> errors.txt || :
show_messages "a subshell" < errors.txt
{ echo one; cd no-such-folder || echo two; no-such-command || echo three; } > all.txt 2>&1
show_messages "a group" < all.txt
type cd no-such-command echo > all.txt 2>&1 || :
show_messages "a builtin to a file" < all.txt
printf 'number %d\n' 1 none 3 2>&1 | show_messages "a builtin to a pipe"
"$shell" -c 'cd no-such-folder 2> /dev/null; printf %d none 2> /dev/null; kill none 2> /dev/null; no-such-command 2> /dev/null' > all.txt 2>&1 || :
show_messages "errors sent to /dev/null" < all.txt

# Each line goes out in one write, so those of shells that write to one file
# stay whole.
errors_in_a_row () {
  local count
  for ((count = 0; count < 200; count++)); do
    cd no-such-folder || :
  done
}
{ errors_in_a_row & errors_in_a_row & errors_in_a_row; wait; } 2> errors.txt
lines=0 whole=0
while IFS= read -r line; do
  lines=$((lines + 1))
  if [[ $line == "$0: line "+([0-9])": cd: no-such-folder: No such file or directory" ]]; then
    whole=$((whole + 1))
  fi
done < errors.txt
echo "errors of three shells in one file: $lines lines, $whole of them whole"

# A subshell starts with the shell's variables, keeps its changes to itself,
# and leaves its exit status in $?.
inherited=parent
status=0
( echo "subshell sees inherited=$inherited"; inherited=subshell; exit 3 ) || status=$?
echo "subshell exited $status and left inherited=$inherited"

# A command substitution gives its output and its exit status, whether it
# runs builtins or a program, which the copy starts and waits for.
status=0
captured=$(echo "made in a copy"; exit 5) || status=$?
echo "command substitution gave [$captured] and exited $status"
status=0
captured=$(probe args 4 "a program in a copy") || status=$?
echo "command substitution of a program gave [$captured] and exited $status"

# declare -p in a command substitution finds a variable local to a caller of
# the function it runs in, which the function holds a nameref to, and says
# what kind it is.
kind_of () {
  local -n nameref=$1
  local type
  if type=$(declare -p "$1" 2> /dev/null); then
    case "${type#* }" in
      -A*) echo "declare -p in a copy: $1 is an associative array of ${#nameref[@]}" ;;
      -a*) echo "declare -p in a copy: $1 is an indexed array of ${#nameref[@]}" ;;
      *) echo "declare -p in a copy: $1 is the string $nameref" ;;
    esac
  else
    echo "declare -p in a copy: $1 is not set"
  fi
}
# shellcheck disable=SC2034 # kind_of reads these through its nameref
callers_locals () {
  local -a indexed=(one two)
  local -A keyed=([a]=1 [b]=2 [c]=3)
  local text=plain
  kind_of indexed
  kind_of keyed
  kind_of text
  kind_of missing
}
callers_locals

# The elements of a pipeline that are builtins, functions or compound
# commands run in copies, and so does a program in a pipeline, which a copy
# starts and waits for.
echo "written by the first element" | while IFS= read -r line; do
  echo "while read in a pipeline got [$line]"
done
{ echo "group: one"; echo "group: two"; } | probe cat
( probe args 0 "subshell: a program"; true ) | probe cat

# Process substitution: an array read from a builtin's output, and a loop
# that reads what other commands write and keeps its variables.
read -r -d '' -a clock_fields < <(times) || :
echo "process substitution: times gave ${#clock_fields[@]} fields"
count=0
while IFS= read -r line; do
  count=$((count + 1))
  echo "process substitution: line $count is [$line]"
done < <(echo first; echo second)
echo "process substitution: the loop kept count=$count"

# A coprocess is a copy with a pipe in each direction to the shell.
# Without job control the shell reaps a coprocess that has ended as it
# reads its next line, and unsets doubler_PID and doubler with it, so the pid
# is kept first and the write and the read share a line.
coproc doubler { read -r number; echo $((number * 2)); }
doubler_pid=$doubler_PID
echo 21 >&"${doubler[1]}"; read -r doubled <&"${doubler[0]}"
wait "$doubler_pid"
echo "coproc doubled 21 to $doubled"

# A background job: $! is its pid, which the job sees as BASHPID, and wait
# gives its exit status.
{ echo "$BASHPID" > background.pid; exit 7; } &
background=$!
status=0
wait "$background" || status=$?
read -r seen < background.pid
echo "background job: wait gave $status"
if [[ $seen == "$background" ]]; then
  echo "background job: \$! was the pid the job saw as BASHPID"
fi

# Windows gives the pid of a process that has ended to a new one, so a program
# can have the pid $! names, that of a background job that has ended.  The
# shell waits for the program all the same, and $! names the job no longer.
# How soon a pid is given again depends on what else the system starts, so
# four copies of the shell, each with a job of the shell's as $!, run programs
# until one has had the pid, or its exit status was not given, or the time is
# up.  The log says which it was.
reuse_seconds=60
run_programs_after_a_job () {
  local job=$! program=0 status started=$SECONDS
  while [[ ! -e reuse.done ]] && ((SECONDS - started < reuse_seconds)); do
    program=$((program + 1))
    status=0
    probe args 3 || status=$?
    if ((status != 3)); then
      echo "program $program after a background job exited 3, and the shell gave $status" >&2
      : > reuse.done
      return 1
    fi
    if [[ $! != "$job" ]]; then
      echo "program $program after a background job had its pid" >&2
      : > reuse.done
    fi
  done
}
copies=()
for copy in 1 2 3 4; do
  { exit 7; } &
  wait "$!" || :
  run_programs_after_a_job &
  copies[copy]=$!
done
lost=0
for copy in "${copies[@]}"; do
  wait "$copy" || lost=$((lost + 1))
done
if [[ ! -e reuse.done ]]; then
  echo "no program had a background job's pid in $reuse_seconds seconds, so that was not checked" >&2
fi
if ((lost == 0)); then
  echo "a program given the pid of an ended background job is waited for"
else
  echo "the shell did not wait for a program after a background job"
fi

# wait gives the exit status of a background job that ended long ago, so
# Windows may give the job's pid to no other process before: the program that
# had it would take the job's place.  The shell keeps the pid for as long as it
# remembers the status, which a wait for every job ends for all but the one $!
# names.  kill -0 finds no ended job, kept or not, so a script that polls a job
# with it goes on.  The shell reaps both jobs after the first program that ends
# later than they do.
yes_or_no () { if "$@"; then echo yes; else echo no; fi; }
# Another program that watches processes can hold an ended one for a moment.
kept_for_good () {
  local tries
  for ((tries = 0; tries < 1000; tries++)); do
    probe ended "$1" || return 1
  done
}
{ exit 7; } &
first=$!
{ exit 5; } &
second=$!
for ((tries = 0; tries < 1000; tries++)); do
  kill -0 "$first" 2> kill.err || kill -0 "$second" 2> kill.err || break
  probe args 0
done
probe args 0
echo "ended jobs: kill -0 finds the first: $(yes_or_no kill -0 "$first" 2> kill.err)"
echo "ended jobs: the shell keeps the first's pid: $(yes_or_no probe ended "$first")"
status=0
wait "$first" || status=$?
echo "ended jobs: wait gave $status for the first"
wait
echo "ended jobs: the shell keeps the first's pid after a wait for all: $(yes_or_no kept_for_good "$first")"
echo "ended jobs: the shell keeps the pid \$! names: $(yes_or_no probe ended "$second")"
status=0
wait "$second" || status=$?
echo "ended jobs: wait gave $status for the second"

# A loop has the shell forget the jobs wait has reaped, but not the one $!
# names.
{ exit 6; } &
wait "$!" || :
for round in 1 2; do : "$round"; done
status=0
wait "$!" || status=$?
echo "ended jobs: after a loop, a second wait for \$! gave $status"

# A command substitution is no job, in a background shell either, so the
# shell does not keep its pid.
{
  substitution=$(give "$BASHPID")
  echo "a background shell keeps the pid of a substitution: $(yes_or_no kept_for_good "$substitution")"
} &
wait "$!"

# A copy of the shell knows its parent's jobs but cannot wait for them.
{ exit 3; } &
status=0
(wait "$!") 2> wait.err || status=$?
if [[ $(< wait.err) == *"wait: pid $! is not a child of this shell" ]]; then
  echo "wait in a copy for the shell's job gave $status, and said why"
fi
status=0
wait "$!" || status=$?
echo "wait in the shell gave $status for it"

# WaitForMultipleObjects waits on 64 processes at most, and the shell has as
# many jobs as it is given: a program runs beside 100, which end when the pipe
# they read does, and the elements of a pipeline of 80 each wait for the one
# before. The pipe ends after a minute even if the shell fails before that.
exec {gate}< <(limit=$((SECONDS + 60)); until [[ -e release ]] || ((SECONDS > limit)); do :; done)
jobs=()
for ((count = 0; count < 100; count++)); do
  { read -r -u "$gate" || exit 2; } &
  jobs[count]=$!
done
status=0
probe args 3 || status=$?
echo "a program beside 100 running jobs exited $status"
: > release
sum=0
for job in "${jobs[@]}"; do
  status=0
  wait "$job" || status=$?
  sum=$((sum + status))
done
exec {gate}<&-
echo "100 jobs that exited 2 gave $sum"
pipeline='echo 1'
for ((count = 1; count < 80; count++)); do
  pipeline+=' | { read -r number; echo "$((number + 1))"; }'
done
eval "$pipeline" > number.txt
echo "a pipeline of 80 counted to $(< number.txt)"

# $$ is the shell's in a copy, and BASHPID is the copy's own.
copy_ids=$(printf '%s %s' "$$" "$BASHPID")
if [[ ${copy_ids% *} == "$$" && ${copy_ids#* } != "$$" && $BASHPID == "$$" ]]; then
  echo "\$\$ is the shell's in a copy and BASHPID is the copy's own"
fi

# Traps: trap -p in a command substitution lists the shell's, and an EXIT
# trap set in a subshell runs when the subshell ends.
trap 'echo parent trap' ERR
echo "trap -p in a copy: $(trap -p ERR)"
trap - ERR
( trap 'echo "EXIT trap ran in the subshell"' EXIT; echo "subshell body" )

# inherit_errexit: a command substitution stops at the first command that
# fails.  It is an argument of echo, whose status is the one that counts, so
# the shell goes on.
echo "inherit_errexit: the copy stopped at false, output [$(false; echo "not reached")]"

# The mask 0200 is one the C library keeps.  The mask is set to 0 at once after,
# so that the files the checks write stay writable.
umask 0200
copied_mask=$(umask)
umask 0
echo "umask in a copy: $copied_mask"

# The locale is the environment's, which is C where it names none, and not
# that of the region in Windows' settings, in whose code page 0xE9 is a letter
# in many regions.
byte=$'\xe9'
if [[ $byte == [[:alpha:]] ]]; then kind=letter; else kind=other; fi
echo "with no locale in the environment, byte 0xE9 is: $kind"
accented=$'\xc3\xa9'
bytes=${#accented}
LC_ALL=en_US.UTF-8
echo "an e with an accent has length $bytes, in en_US.UTF-8 ${#accented}, and in a copy $(echo "${#accented}")"
unset LC_ALL

# A shell starts whatever name the environment has.  POSIX is C, and so is a name
# the C library does not know, of which bash warns where LC_ALL has it.
for name in POSIX C.UTF-8 no-such-locale; do
  for variable in LC_ALL LANG; do
    status=0
    got=$(
      export "$variable=$name" 2> /dev/null
      "$shell" -c 'if [[ $(printf "\351") == [[:alpha:]] ]]; then kind=letter; else kind=other; fi
        echo "byte 0xE9 is $(echo "$kind")"' 2>&1
    ) || status=$?
    got=${got#*: }
    echo "$variable=$name: ${got//$'\n'/, }, exited $status"
  done
done

# Names are UTF-8 in every locale, as Windows holds them in UTF-16: a letter that
# code page 1252 has, letters it has not, and a name of more than 260 bytes.  The
# program names, which uses no code page, makes a directory with the name, and
# says what the directory holds and what bash hands a program.
use_name='
  name=$1 units=$2
  tell () { if "${@:2}" 2> /dev/null; then echo "$1"; else echo "not $1"; fi; }
  make () { echo text > "$name" && [[ $(names files .) == "$units" ]]; }
  find () { local files=(*); [[ ${files[*]} == "$name" ]]; }
  read_back () { local text; read -r text < "$name" && [[ $text == text ]]; }
  hand () { names words "$name" > ../words && [[ $(< ../words) == "$units" ]]; }
  use () { tell found find; tell read read_back; tell there [ -f "$name" ]; tell handed hand; }
  names directory "$LANG" $units
  tell entered cd "$LANG/$name"
  tell made make
  use
  echo "in a copy:"
  (use)
'
japanese=$'\xe6\x97\xa5\xe6\x9c\xac'
printf -v long "$japanese%.0s" {1..44}
printf -v long_units '65e5 672c%.0s ' {1..44}
for LANG in C en_US.UTF-8; do
  export LANG
  show_script "$LANG, 00e9" "$use_name" "$shell" "$accented" 00e9
  show_script "$LANG, 65e5 672c" "$use_name" "$shell" "$japanese" "65e5 672c"
  show_script "$LANG, a name of 264 bytes" "$use_name" "$shell" "$long" "${long_units% }"
done
unset LANG

# Windows counts a command line in characters, 32766 at most, and not in the
# bytes they take in UTF-8.
show_script "20000 letters of two bytes" 'printf -v word "\303\251%.0s" {1..20000}
  units=$(names words "$word") && echo "a program is handed $(((${#units} + 1) / 5))"'

# command_not_found_handle runs in a copy.
# shellcheck disable=SC2329 # bash calls it for a command it cannot find
command_not_found_handle () {
  if [[ $BASHPID != "$$" ]]; then
    echo "command_not_found_handle: ran in a copy with [$*]"
  fi
  return 127
}
status=0
no-such-command one "two words" || status=$?
echo "command_not_found_handle: the command exited $status"
unset -f command_not_found_handle

# Subshells nested five deep.
nested=outermost
( nested="$nested>1"; ( nested="$nested>2"; ( nested="$nested>3"; ( nested="$nested>4"; ( nested="$nested>5"; echo "nested subshells: $nested at level $BASH_SUBSHELL" ) ) ) ) )
echo "nested subshells: the shell still has $nested"

# Five hundred command substitutions in a row.  How long they take differs
# between machines, so it goes to the log, and the answer file holds that
# they all ran.
start=$SECONDS
for ((i = 1; i <= 500; i++)); do
  last=$(printf '%s' "$i")
done
echo "500 command substitutions in a row: the last gave $last"
echo "500 command substitutions took $((SECONDS - start)) s" >&2

# What a read or a command leaves of a pipe stays there for the next reader
# and goes to no other: a here-string and a process substitution are pipes.
read -r one <<< $'one\ntwo'
read -r other <<< other
echo "pipes: a read from each of two here-strings got [$one] and [$other]"
while read -r outer; do
  while read -r inner; do echo "pipes: nested loops read $outer $inner"; done <<< $'1\n2'
done <<< $'a\nb'
{ read -r one; mapfile -t rest; } <<< $'one\ntwo\nthree'
echo "pipes: read got [$one] and mapfile [${rest[*]}]"
echo "a line of a file" > line.txt
read -r one < <(printf 'one\ntwo\n')
read -r other < line.txt
echo "pipes: a read from a pipe got [$one], and one from a file [$other]"
printf '%s\n' first second third | { read -r one; echo "pipes: read got [$one] and a program:"; probe cat; }

# A script that comes through a pipe goes on after its first program, and a
# program in it can read what follows.
status=0
printf '%s\n' 'probe args 0 "the first program"' 'echo "after the first program"' 'probe cat' 'read by the second' | "$shell" || status=$?
echo "a script through a pipe exited $status"
status=0
printf '%s\n' 'set -e' 'probe args 0' '(exit 3)' 'echo "went on"' | "$shell" || status=$?
echo "a script through a pipe that fails at its end exited $status"

# read -t ends when its time is up though the pipe's writer goes on, with what
# has come till then, and waits for a line that comes in time, however far off
# the time is; read -t 0 says whether a read would wait, and fails for a
# descriptor that is closed.  The writer and the reader each make a file where
# the other waits for it, for a minute at most.
until_there () {
  local limit=$((SECONDS + 60))
  until [[ -e $1 ]] || ((SECONDS > limit)); do :; done
}
{ printf 'part of a line'; : > begun; until_there timed-out; } | {
  until_there begun
  status=0
  read -r -t 0.5 line || status=$?
  : > timed-out
  echo "read -t: [$line] when the time was up, status $status"
}
for timeout in 60 999999999; do
  { until_there "asked-$timeout"; echo "a line"; } | {
    : > "asked-$timeout"
    status=0
    read -r -t "$timeout" line || status=$?
    echo "read -t $timeout: [$line] in time, status $status"
  }
done
{ until_there polled; printf 'one\ntwo\n'; : > written; } | {
  status=0
  read -r -t 0 || status=$?
  : > polled
  until_there written
  read -r -t 60 line
  read -r -t 0
  echo "read -t 0: $status before there is a line, $? when there is one"
}
status=0
read -r -t 0 <&- || status=$?
echo "read -t 0: $status for a closed descriptor"

# A line typed on a console ends in CR LF, which a read of it gives as a
# newline, from /dev/tty and as standard input.  probe types into the build's
# console, which a sandboxed build has to itself.
probe type "a typed line"
read -r line < /dev/tty
echo "a console: ${line@Q} from /dev/tty"
probe type "another line"
"$shell" -c 'read -r line; echo "a console: ${line@Q} from standard input"' < /dev/tty

# A signal with a trap ends `wait' at once, with a status that says which, and
# runs the trap during `read -t', which then goes on.  The signal is the one
# for Ctrl+Break, 21, for which bash has no name; Ctrl+C's comes the same way.
# What the script starts ignores it, and goes on until the script says so.  A
# substitution's copy of the shell would not, so there is none after `wait'.
{
  declare -f until_there
  probe cat << 'END'
trap ': > trapped' 21
exec {lines}< <(trap '' 21; : > writing; until_there trapped; echo "a line"; until_there finished)
(trap '' 21; : > working; until_there finished; : > ended) &
until_there writing
until_there working
: > interruptible
read -r -t 60 line <&"$lines"
echo "a signal during read -t: status $?, [$line] once the trap had run"
wait
status=$?
if [[ -e ended ]]; then job="has ended"; else job="goes on"; fi
echo "a signal during wait: status $status, the job $job"
wait "$!"
echo "a signal during wait for one job: status $?"
: > finished
END
} > interrupted.sh
probe interrupt interruptible "$shell" interrupted.sh

# A here-document, a here-string or a ${ command; } substitution too large for
# a pipe is held in a temporary file, which bash deletes while it has the file
# open.  The string is 131072 bytes, twice the 65536 the port gives a pipe,
# made by doubling a string of 32 bytes twelve times.  It is not exported, as
# Windows holds at most 32 KB in one environment variable.
big=0123456789abcdefghijklmnopqrstuv
for ((i = 0; i < 12; i++)); do
  big=$big$big
done
IFS= read -r line <<EOT
$big
EOT
if [[ $line == "$big" ]]; then
  echo "here-document: ${#big} bytes read back whole"
fi
probe cat <<< "$big" > big.out
IFS= read -r line < big.out
if [[ $line == "$big" ]]; then
  echo "here-string to probe cat: ${#big} bytes copied whole"
fi
whole=0
for ((i = 1; i <= 30; i++)); do
  copy=$(IFS= read -r line <<< "$big"; printf '%s' "$line")
  if [[ $copy == "$big" ]]; then
    whole=$((whole + 1))
  fi
done
echo "here-strings in command substitutions: $whole of 30 read back whole"
copy=${ printf '%s\n' "$big"; }
if [[ $copy == "$big" ]]; then
  echo "\${ command; } substitution: ${#big} bytes read back whole"
fi
unset big line copy

# A pipeline of ten builtins and functions, each element a copy.
count_up () {
  local number
  read -r number
  echo $((number + 1))
}
echo 0 | count_up | count_up | count_up | count_up | count_up | count_up | count_up | count_up | { read -r total; echo "pipeline of ten elements counted to $total"; }

# pipefail: the pipeline takes the exit status of the last element that
# fails.  PIPESTATUS holds each element's exit status in order, and a `!'
# before the pipeline negates its status and leaves PIPESTATUS as it is.
read_and_fail () {
  read -r _
  return 4
}
set -o pipefail
status=0
echo first | { read -r line; echo "the middle element read [$line] and fails"; false; } | { read -r rest; echo "pipefail: the last element read [$rest]"; } || status=$?
echo "pipefail: the pipeline exited $status"
status=0
echo input | read_and_fail | (exit 3) | true || status=$?
echo "pipefail: of failures with 4 and 3 the pipeline exited $status"
set +o pipefail
echo input | read_and_fail | (exit 3) | true
echo "PIPESTATUS: a builtin, a function, a subshell and a builtin gave ${PIPESTATUS[*]}"
! echo input | read_and_fail | true
echo "PIPESTATUS: a negated pipeline gave ${PIPESTATUS[*]} and exited $?"

# lastpipe: the last element runs in this shell, and its status ends PIPESTATUS.
shopt -s lastpipe
! echo input | read_and_fail | read -r _
echo "lastpipe: ${PIPESTATUS[*]}"
shopt -u lastpipe

# SIGPIPE: a builtin that writes to a pipe whose reader has gone ends as if
# by SIGPIPE, which is status 141, unless the shell ignores the signal, and
# then the write fails and the builtin goes on.
while :; do echo y; done | { read -r first; echo "SIGPIPE: the reader took [$first]"; }
echo "SIGPIPE: the writer that never stops gave ${PIPESTATUS[*]}"
for ((count = 0; count < 10000; count++)); do cd no-such-folder; done 2>&1 | read -r _ || :
echo "SIGPIPE: the writer of 10000 errors gave ${PIPESTATUS[*]}"
trap '' PIPE
while :; do echo y 2>/dev/null || break; done | { read -r first; echo "SIGPIPE ignored: the reader took [$first]"; }
echo "SIGPIPE ignored: the writer gave ${PIPESTATUS[*]}"
trap - PIPE

# BASH_XTRACEFD: a copy traces to the file the variable names, which it opens
# again.
exec 3> trace.out
BASH_XTRACEFD=3
( set -x; : traced in a copy )
unset BASH_XTRACEFD
while IFS= read -r line; do
  echo "BASH_XTRACEFD: the copy traced [$line]"
done < trace.out

# Regular expressions: [[ string =~ regex ]] is true where the POSIX extended
# regex matches anywhere in the string, and sets BASH_REMATCH to the whole
# match and then each group.  A failed match exits 1.
if [[ abc =~ ^a(b)c$ ]]; then
  echo "regex: abc matched ^a(b)c\$ with ${#BASH_REMATCH[@]} elements, [${BASH_REMATCH[0]}] and [${BASH_REMATCH[1]}]"
fi
status=0
[[ abd =~ ^a(b)c$ ]] || status=$?
echo "regex: abd against ^a(b)c\$ exited $status"
if [[ build-2026 =~ ^[a-z]+-([0-9]{4})$ ]]; then
  echo "regex: a bracket expression and an interval matched, group [${BASH_REMATCH[1]}]"
fi
status=0
[[ ab1 =~ ^[[:alpha:]]+$ ]] || status=$?
echo "regex: ab1 against ^[[:alpha:]]+\$ exited $status"

# nocasematch makes the match ignore case.
shopt -s nocasematch
if [[ ABC =~ ^a(b)c$ ]]; then
  echo "regex: with nocasematch ABC matched ^a(b)c\$, group [${BASH_REMATCH[1]}]"
fi
shopt -u nocasematch
status=0
[[ ABC =~ ^a(b)c$ ]] || status=$?
echo "regex: without nocasematch ABC against ^a(b)c\$ exited $status"

# A regex from a variable, with backreferences.
pattern='^(.)(.)\2\1$'
if [[ abba =~ $pattern ]]; then
  echo "regex: a variable's backreferences matched abba, groups [${BASH_REMATCH[1]}] and [${BASH_REMATCH[2]}]"
fi

# The tests nixpkgs' setup.sh makes, as it writes them: a #! line, a variable
# name and the hash that begins a store path's name.
if [[ '#!/bin/sh' =~ \#! ]]; then
  echo "regex: \\#! matched a script's first line"
fi
if ! [[ 9lives =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
  echo "regex: 9lives is not a variable name"
fi
if [[ abcdefghijklmnopqrstuvwxyz012345-hello =~ ^[a-z0-9]{32}- ]]; then
  echo "regex: a store path's hash and dash matched ^[a-z0-9]{32}-"
fi

# Pathname expansion: a pattern gives the names in a directory that match
# it, sorted, and test tells a file from a directory.  The last pattern's
# directory is a store path, spelled with a drive letter and backslashes.
: > glob-a.txt
: > glob-b.txt
: > glob-c.log
names=(glob-*.txt)
echo "glob: glob-*.txt gave ${names[*]}"
for name in glob-c.*; do
  if [ -f "$name" ]; then
    echo "glob: $name is a file"
  fi
done
for name in "$probe"/b*; do
  if [ -d "$name" ]; then
    echo "glob: ${name##*/} in probe's output is a directory"
  fi
done

# A program named by a path relative to the working directory, as a
# makefile's recipe names one it built, run from a copy that changed to the
# program's directory.
status=0
( cd "$probe\\bin" && ./probe args 0 relative ) > relative.out || status=$?
while IFS= read -r line; do
  echo "a program by a relative path printed $line"
done < relative.out
echo "a program by a relative path exited $status"

# bash -c, as make runs a recipe through its SHELL: a list whose first
# command writes a file the second reads.
status=0
"$BASH" -c 'probe args 0 listed > listed.out && probe cat < listed.out' > listed-copy.out || status=$?
while IFS= read -r line; do
  echo "bash -c ran a list that printed $line"
done < listed-copy.out
echo "bash -c exited $status"

# GNU make running recipes through this bash as its SHELL, as setup.sh's
# phases run make: a builtin, a redirection, and a list whose first command
# writes a file the second reads.  The builtin's word is quoted, which takes
# it to the shell: make runs a line of plain words itself, as a program, and
# its Windows build counts echo among those.  SHELL is the program's path with its
# .exe, as setup.sh gives it: make takes a shell only at the exact path it
# names.  A target that fails is made again with make's account of the jobs
# it starts, which goes to the log.
printf 'echoed:\n\techo "made"\nredirected:\n\tprobe args 0 made > made.out\nlisted:\n\tprobe args 0 a > made-list.out && probe cat < made-list.out\n' > recipes.mk
for target in echoed redirected listed; do
  status=0
  "$make" -s -f recipes.mk SHELL="$shell" "$target" > "make-$target.out" || status=$?
  if [ "$status" -ne 0 ]; then
    "$make" --debug=j -f recipes.mk SHELL="$shell" "$target" >&2 || true
  fi
  while IFS= read -r line; do
    echo "make $target through bash printed $line"
  done < "make-$target.out"
  echo "make $target through bash exited $status"
done
while IFS= read -r line; do
  echo "make redirected through bash wrote $line"
done < made.out

# GNU make running a #! script itself, as it runs a line of plain words: it
# reads the script's first line, keeps the base name of the interpreter that
# names, and starts that program with the script as its argument.  The
# makefile's PATH holds this bash's directory, as the stdenv's holds it, so
# make finds the interpreter there, where a program started by name alone is
# searched for in Windows' system directory first, which holds a bash.exe of
# its own on a host with WSL.  greet exits 4, which make reports as its own
# status 2, naming 4 in the log.  A second run, which only goes to the log,
# shows the program make starts.
printf 'direct:\n\tgreet\n' > direct.mk
status=0
PATH="$PATH:${shell%/*}" "$make" -s -f direct.mk SHELL="$shell" direct > make-direct.out || status=$?
PATH="$PATH:${shell%/*}" "$make" --debug=j -f direct.mk SHELL="$shell" direct >&2 || true
while IFS= read -r line; do
  echo "make ran a script by its #! line and it printed $line"
done < make-direct.out
echo "make ran a script by its #! line and exited $status"

# The check every configure script autoconf writes makes before anything
# else: that pwd names a directory, and that busybox's ls -di gives . the same
# entry before and after a cd to what pwd named.  configure runs it after
# set -o posix, where cd fails if bash cannot canonicalise the directory's
# name and default mode goes on to chdir, so it runs in both modes.  What each
# step gave goes to the log.
autoconf_working_directory () {
  local ac_pwd ac_ls_di ac_pwd_ls_di
  ac_pwd=$(pwd)
  ac_ls_di=$("$ls" -di .) || ac_ls_di="ls exited $?"
  ac_pwd_ls_di=$(cd "$ac_pwd" && "$ls" -di .) || ac_pwd_ls_di="cd and ls exited $?"
  echo "autoconf's check in $1 mode: pwd gave [$ac_pwd], ls -di . gave [$ac_ls_di], and after cd [$ac_pwd_ls_di]" >&2
  [ -n "$ac_pwd" ] && [ "$ac_ls_di" = "$ac_pwd_ls_di" ]
}
if autoconf_working_directory default; then
  echo "autoconf's working directory check passes"
else
  echo "autoconf's working directory check fails"
fi
if ( set -o posix; autoconf_working_directory POSIX ); then
  echo "autoconf's working directory check passes in POSIX mode"
else
  echo "autoconf's working directory check fails in POSIX mode"
fi

# A large array is in a copy.  It comes after every other copy, as freeing
# it does not shrink the heap bash's malloc holds, which each copy reads.
numbers=({1..100000})
echo "a copy sees $(printf '%s elements, the last %s' "${#numbers[@]}" "${numbers[99999]}")"
unset numbers

# bash.exe's headers, and those of fork-probe, which is linked as bash is:
# each keeps its relocations and asks for address randomisation, so that
# Windows maps it at one base in every process while one has it mapped, and
# a copy finds the image where its parent has it, inside a sandbox that
# relocates every image too.
for program in "$shell" "$probe\\bin\\fork-probe.exe"; do
  name=${program##*[\\/]}
  status=0
  probe image "$program" > image.out || status=$?
  while IFS= read -r line; do
    echo "probe image $name: $line"
  done < image.out
  echo "probe image $name exited $status"
done

# fork-probe tries the port's fork from C, and prints a line for each thing
# it tried that says whether it held, which the answer file holds.  The
# second run has the region's preferred address taken, so that the region is
# elsewhere, and the third makes an access violation on the shell stack,
# which a process that fails it does not survive.  Detail goes to the build
# log, as does what the measuring run finds, which differs between machines:
# the address map, and the image base of processes of one program.
status=0
fork-probe > fork-probe.out || status=$?
while IFS= read -r line; do
  echo "fork-probe: $line"
done < fork-probe.out
echo "fork-probe exited $status"

status=0
fork-probe fallback > fork-probe-fallback.out || status=$?
while IFS= read -r line; do
  echo "fork-probe fallback: $line"
done < fork-probe-fallback.out
echo "fork-probe fallback exited $status"

status=0
fork-probe fault > fork-probe-fault.out || status=$?
while IFS= read -r line; do
  echo "fork-probe fault: $line"
done < fork-probe-fault.out
echo "fork-probe fault exited $status"

status=0
fork-probe measure >&2 || status=$?
echo "fork-probe measure exited $status"
