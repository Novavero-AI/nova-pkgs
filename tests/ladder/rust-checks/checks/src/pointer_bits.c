/* Compiled by the cc crate from the build script, with the C compiler and
   flags buildRustPackage gives it, and linked into the program, which prints
   what it returns: the width of a pointer as the C compiler sees the
   target. */
unsigned int checks_pointer_bits(void) { return (unsigned int)(sizeof(void *) * 8); }
