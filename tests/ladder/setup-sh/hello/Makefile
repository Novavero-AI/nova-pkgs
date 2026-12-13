# A program as a package's own makefile builds, checks and installs it, the
# targets setup.sh's build, check and install phases run.

PREFIX ?= /usr/local

.PHONY: check install

hello.exe: hello.c
	$(CC) $(CFLAGS) -o hello.exe hello.c

# A redirection and && are shell syntax, so make runs this line through its
# SHELL, which setup.sh's phases give as the bash under test.  The program is
# named by a relative path: a store path that make expanded into a line the
# shell reads would lose its backslashes.
check: hello.exe
	./hello.exe > check.out && grep -q 'hello from' check.out

install: hello.exe
	mkdir -p $(PREFIX)/bin
	cp hello.exe $(PREFIX)/bin
