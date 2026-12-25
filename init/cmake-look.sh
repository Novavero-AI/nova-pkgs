# shellcheck shell=bash
# shellcheck disable=SC2154
# The look at a CMake project that init/cmake.nix reads: the configure phase of
# the project's own recipe, which keeps what CMake says and does not fail when
# CMake does.  A path in the project is written relative to the project's
# folder, and in reply/, built and installed relative to its build folder.
#
#   status      0 where CMake configures the project and ninja has a rule for
#               every file that building it needs
#   errors      what CMake or ninja says where one of them stops
#   asked       the calls in the project's own files that ask for a library, a
#               file or a download, from CMake's trace, a JSON object a line
#   fetched     the names FetchContent would download
#   not-found   the packages find_package did not find, as a CMake list
#   cache       the lines of CMake's cache that name the project, and what it
#               did not find
#
# and of a build that neither stops:
#
#   codemodel.json, reply/
#               what the file API says of the build
#   built       the files that building the project makes or reads
#   installed   those that the project's install rules put into the package, and
#               a dot where they put anything there
#   stopped     what CMake says of the install rule that stops, if one does
#   unlinked    the libraries of the link lines that the linker does not find

# A grep that finds nothing is an answer.
set +e

# The project is in a folder of its own, and what the look writes beside it.
top=${PWD%/*}
: "${cmakeBuildDir:=build}"
build=$PWD/$cmakeBuildDir
export kept=$top/kept
# What an earlier build in the project's own folder has downloaded.
rm -rf "$build/_deps"
mkdir -p "$kept/reply" "$top/look" "$build/.cmake/api/v1/query"
: > "$build/.cmake/api/v1/query/codemodel-v2"
touch "$kept/not-found"
cat > "$top/look/find.cmake" << 'EOF'
cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL get_property not_found GLOBAL PROPERTY PACKAGES_NOT_FOUND)
cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL file WRITE "$ENV{kept}/not-found" "${not_found}")
EOF
# Told not to download, FetchContent names what it would have.  Otherwise it
# asks a server that does not answer again and again, for minutes.  A project
# may set one of the two for find.cmake itself.
cmakeFlagsArray+=(
  -DFETCHCONTENT_FULLY_DISCONNECTED=ON
  --trace-expand --trace-format=json-v1 "--trace-redirect=$top/look/trace.json"
  "-DCMAKE_PROJECT_INCLUDE=$top/look/find.cmake"
  "-DCMAKE_PROJECT_TOP_LEVEL_INCLUDES=$top/look/find.cmake"
)
(
  set -e
  cmakeConfigurePhase
  ninja -n
) > "$top/look/log" 2>&1
echo $? > "$kept/status"

inProject() {
  sed "s|$PWD/||g"
}
inBuild() {
  sed "s|$build/||g; s|$PWD/|../|g; s|$top/|../../|g"
}
# A file of the project need not be UTF-8, which a text of Nix is, nor is what
# ninja says of one.  A mark goes after each character of more than one byte and
# in place of each other byte that is not ASCII, where a ? is left for it.
more='[\0200-\0277]'
character="[\0302-\0337]$more|\0340[\0240-\0277]$more|[\0341-\0354\0356\0357]$more$more|\0355[\0200-\0237]$more"
character+="|\0360[\0220-\0277]$more$more|[\0361-\0363]$more$more$more|\0364[\0200-\0217]$more$more"
printf '%b\n' "s/($character)|[\0200-\0377]/\\\\1\0001/g" 's/([\0200-\0377])\0001/\\1/g' 's/\0001/?/g' > "$top/look/utf8.sed"
inUTF8() {
  LC_ALL=C sed -E -f "$top/look/utf8.sed"
}

# An error of CMake goes on until a line that is not indented.
errors=$(
  inProject < "$top/look/log" |
    awk '/^[^ ]/ { wanted = /^(CMake Error|ninja: error)/ || wanted && /^Call Stack/ } wanted'
)
echo "${errors:-$(tail -n 20 "$top/look/log" | inProject)}" | inUTF8 > "$kept/errors"

calls='find_(package|library|program|path|file)|check_include_files?(_cxx)?|pkg_check_modules|pkg_search_module|externalproject_add|fetchcontent_(declare|populate|setpopulated)'
grep -iE "\"cmd\":\"($calls)\"|\"args\":\[\"(DOWNLOAD\"|FETCHCONTENT_SOURCE_DIR_[^\"]*\",\"[^\"])" "$top/look/trace.json" | inProject | inUTF8 |
  sed 's|"file":"[^"]*/FetchContent\.cmake"|"file":"FetchContent.cmake"|' | grep -E '"file":"[^/:"][^:"]*(:[0-9]+:EVAL)*"' |
  grep -v "\"file\":\"$cmakeBuildDir/CMakeFiles/" > "$kept/asked"
grep -F ' to already be populated' "$top/look/trace.json" | inUTF8 |
  sed -n 's/.*source directory for dependency \([^ ]*\) to already.*/\1/p' > "$kept/fetched"
grep -E '^CMAKE_PROJECT_(NAME|VERSION):|-NOTFOUND$|:INTERNAL=$' "$build/CMakeCache.txt" | inUTF8 > "$kept/cache"

if [[ $(< "$kept/status") == 0 ]]; then
  for file in "$build"/.cmake/api/v1/reply/*.json; do
    sed 's|\\\\|/|g' "$file" | inBuild > "$kept/reply/${file##*/}"
  done
  mv "$kept"/reply/codemodel-*.json "$kept/codemodel.json"

  # The project's install rules are run over a build whose files hold no more
  # than their names, so what they put into the package says which file it is.
  # A file left over from a build in the project's own folder is not one of
  # them.  ninja writes a name in the code page of Windows.
  cat > "$top/look/install.cmake" << 'EOF'
execute_process(COMMAND ninja -t clean)
execute_process(COMMAND ninja -t inputs --no-shell-escape all OUTPUT_VARIABLE built ENCODING ANSI)
string(REPLACE "\\" "/" built "${built}")
file(WRITE "$ENV{kept}/built" "${built}")
string(REPLACE "\n" ";" built "${built}")
# A file in a folder comes before one with the folder's name.
list(SORT built ORDER DESCENDING)
foreach(file IN LISTS built)
  if(NOT EXISTS "${CMAKE_SOURCE_DIR}/${file}" AND NOT EXISTS "${file}")
    file(WRITE "${file}" "the build's ${file}")
  endif()
endforeach()
execute_process(COMMAND "${CMAKE_COMMAND}" -P cmake_install.cmake RESULT_VARIABLE stopped)
file(GLOB_RECURSE files "$ENV{out}/*")
foreach(file IN LISTS files)
  file(READ "${file}" text LIMIT 1000)
  if(text MATCHES "^the build's (.*)")
    file(APPEND "$ENV{kept}/installed" "${CMAKE_MATCH_1}\n")
  endif()
endforeach()
if(files)
  file(APPEND "$ENV{kept}/installed" ".\n")
endif()
if(stopped)
  message(FATAL_ERROR "the install rules stop")
endif()
EOF
  touch "$kept/built" "$kept/installed" "$kept/stopped"
  if ! (cd "$build" && cmake -P "$top/look/install.cmake") > "$top/look/log" 2>&1; then
    # The reason that follows a file it does not find is another call's.
    inProject < "$top/look/log" | inUTF8 |
      awk '/^[^ ]/ { wanted = sub(/^CMake Error( at [^ ]* \([a-z_]*\))?:/, "") && !seen++ } wanted' |
      tr -s '\r\n ' ' ' | sed 's/\(cannot find "[^"]*"\):.*/\1/' > "$kept/stopped"
  fi
  for file in built installed; do
    inBuild < "$kept/$file" > "$top/look/$file"
    mv "$top/look/$file" "$kept/$file"
  done

  # The linker names every library that it does not find, in the project's own
  # folders or the packages'.
  mapfile -t flags < <(
    grep -ohE '"-[lL]([^"\\]|\\.)*"' "$kept"/reply/target-*.json |
      sed 's/\\"//g; s/^"//; s/"$//; /^-l/ s/ /\n/g' | sort -u
  )
  echo 'int main (void) { return 0; }' > "$top/look/look.c"
  (cd "$build" && gcc -o "$top/look/look.exe" "$top/look/look.c" "${flags[@]}" 2>&1) |
    sed -n 's/.*cannot find -l\([^ :]*\).*/\1/p' > "$kept/unlinked"
fi

set -e
# What the project wrote there.
rm -rf "$out"
mv "$kept" "$out"
