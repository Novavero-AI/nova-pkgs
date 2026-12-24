# shellcheck shell=bash
# perl's setup hook, which a package that takes perl as a build input sources.
#
# perl gives a command that needs a shell to PERL5SHELL, and without it to
# Windows' cmd.exe, a program from outside the store, so this names cmd-sh.  The
# makefiles that MakeMaker writes for a module name the same shell.
export PERL5SHELL='@cmdSh@ /x/d/c'
