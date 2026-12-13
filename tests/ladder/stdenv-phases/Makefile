# A program as a package's own makefile builds, checks and installs it, the
# targets the stdenv's build, check and install phases run.  configure
# writes config.mk.

include config.mk

hello.exe: hello.c
	$(CC) $(CFLAGS) -DBUILD='"$(build)"' -o hello.exe hello.c

# A redirection and && are shell syntax, so make runs this line through its
# SHELL, which the stdenv's phases give as bash.  The program is named by a
# relative path: a store path that make expanded into a line the shell reads
# would lose its backslashes.  The flags configure was given hold the
# backslash a package wrote on purpose, and a prefix with none, since the
# stdenv spells the paths it hands over with forward slashes.
check: hello.exe
	./hello.exe > check.out && grep -q 'hello from' check.out
	grep -qxF -- '--program-prefix=a\b' config.flags
	grep -q '^--prefix=[^\\]*$$' config.flags

install: hello.exe
	mkdir -p $(prefix)/bin
	cp hello.exe $(prefix)/bin

.PHONY: check install
