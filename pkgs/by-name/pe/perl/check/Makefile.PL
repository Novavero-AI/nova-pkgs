# A module with a function in C that links a library of Windows.  MakeMaker takes it
# from the compiler's directories or, where it does not know those, from Windows'
# own, system32, which is no input of the build.
use strict;
use warnings;
use ExtUtils::MakeMaker;

WriteMakefile(
    NAME    => 'Check',
    VERSION => '1.0',
    LIBS    => ['-lws2_32'],
    PM      => { 'Check.pm' => '$(INST_LIB)/Check.pm' },
);
