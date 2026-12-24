# A program as a package's own makefile builds, checks and installs it, the
# targets the stdenv's build, check and install phases run.  configure
# writes config.mk.

include config.mk

hello.exe: hello.c libbuild.a
	$(CC) $(CFLAGS) -o hello.exe hello.c -L. -lbuild

# A static library, by the names of the archiver and of ranlib, as a makefile
# written by hand has them.
libbuild.a: build.c
	$(CC) $(CFLAGS) -DBUILD='"$(build)"' -c build.c
	ar rc libbuild.a build.o
	ranlib libbuild.a

# A redirection and && are shell syntax, so make runs this line through its
# SHELL, which the stdenv's phases give as bash.  The program is named by a
# relative path: a store path that make expanded into a line the shell reads
# would lose its backslashes.  The flags configure was given hold the
# backslash a package wrote on purpose, and a prefix with none, since the
# stdenv spells the paths it hands over with forward slashes.
#
# The ar on PATH is binutils', not busybox's applet of that name.
check: hello.exe
	./hello.exe > check.out && grep -q 'hello from' check.out
	ar --version | grep -q '^GNU ar '
	grep -qxF -- '--program-prefix=a\b' config.flags
	grep -q '^--prefix=[^\\]*$$' config.flags

install: hello.exe
	mkdir -p $(prefix)/bin
	cp hello.exe $(prefix)/bin

.PHONY: check install
