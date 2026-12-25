# Reads cargo's graph of a build, which has a unit to a line here, and prints what
# has to be compiled for the build scripts that ask for something and for those of
# the project's own packages, by the names that cargo-look-compilers.c looks for
# (cargo-look.sh): CRATE@VERSION@TARGET for a unit, and CRATE@VERSION@ for the C of a
# crate.  Of the C, that is what goes into the library of a crate that a script is
# built from, and all of the project's own, whose script may run what it compiles.
#
# A script asks where it is built from one of the crates in finders.  Running it
# needs the script compiled, and the scripts run that it gets a DEP_ variable from,
# which are the units that its own names.  A unit names others by their number, from
# 0, and has the mode build where it is a script or what one is built from.  A graph
# with no unit is one that this does not read, and fails.

BEGIN {
  split(finders, list)
  for (i in list) finder[list[i]]
}

function field(name) {
  if (!match($0, "\"" name "\":\"[^\"]*")) return ""
  return substr($0, RSTART + length(name) + 4, RLENGTH - length(name) - 4)
}

function asks(unit, list, count, i) {
  if (!(unit in answer)) {
    answer[unit] = crate[unit] in finder
    count = split(needs[unit], list)
    for (i = 1; i <= count && !answer[unit]; i++)
      if (mode[list[i]] == "build") answer[unit] = asks(list[i])
  }
  return answer[unit]
}

function need(unit, list, count, i) {
  if (unit in needed) return
  needed[unit]
  count = split(needs[unit], list)
  for (i = 1; i <= count; i++) need(list[i])
}

/^[{]"pkg_id":/ {
  unit = total++
  mode[unit] = field("mode")
  target = field("name")
  gsub(/-/, "_", target)
  package[unit] = field("pkg_id")
  file[unit] = package[unit] "@" target
  script[unit] = /"custom-build"/
  own[unit] = field("own")
  crate[unit] = package[unit]
  sub(/@.*/, "", crate[unit])
  sub(/.*"dependencies":/, "")
  while (match($0, /"index":[0-9]+/)) {
    needs[unit] = needs[unit] " " substr($0, RSTART + 8, RLENGTH - 8)
    $0 = substr($0, RSTART + RLENGTH)
  }
}

END {
  if (!total) exit 1
  for (unit = 0; unit < total; unit++)
    if (mode[unit] == "run-custom-build" && (own[unit] || asks(unit))) need(unit)
  for (unit in needed) {
    if (mode[unit] != "build") continue
    print file[unit]
    if (own[unit] || !script[unit]) print package[unit] "@"
  }
}
