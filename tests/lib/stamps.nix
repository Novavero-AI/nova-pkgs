# The script of the ladder checks named stamps, which writes a line for each
# program and DLL under a directory: its path and the TimeDateStamp of its
# COFF file header.
#
#   sh stamps.sh OUTPUT DIRECTORY
#
# od reads an integer in the machine's byte order, which on Windows is the PE
# format's little-endian; the signature is the bytes P, E, 0 and 0.
writeText:
writeText "stamps.sh" ''
  out=$1
  cd "$2" || exit
  find . -type f | sort | while read -r file; do
    case $file in
      *.exe | *.dll) ;;
      *) continue ;;
    esac
    header=$(( $(od -A n -t u4 -j 60 -N 4 "$file") ))
    signature=$(od -A n -t x1 -j "$header" -N 4 "$file" | tr -d ' ')
    if [ "$signature" = 50450000 ]; then
      echo "$file $(( $(od -A n -t u4 -j $((header + 8)) -N 4 "$file") ))"
    else
      echo "$file has no PE signature"
    fi
  done > "$out"
''
