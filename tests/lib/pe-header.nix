# pe_header FILE, a function for the scripts of the ladder's checks: the
# machine and the optional header's magic of a PE image, in hex, as od reads
# them.  The PE header's offset is the 32-bit value at 60, the machine the 16
# bits after its 4-byte signature, and the magic the 16 bits after the
# 20-byte COFF header.
''
  pe_header() {
    header=$(( $(od -A n -t u4 -j 60 -N 4 "$1") ))
    machine=$(( $(od -A n -t u2 -j $((header + 4)) -N 2 "$1") ))
    magic=$(( $(od -A n -t u2 -j $((header + 24)) -N 2 "$1") ))
    printf '%s: machine 0x%x, optional header magic 0x%x\n' "$1" "$machine" "$magic"
  }
''
