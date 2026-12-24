# What a build that takes perl uses: a module built for it, those with C code
# that come with it, commands that need a shell, and its configuration.
use strict;
use warnings;
use threads;
use Test::More;

use Config;
use Digest::SHA qw(sha256_hex);
use Encode qw(decode encode);
use List::Util qw(sum);
use POSIX qw(floor);
use Socket qw(inet_aton inet_ntoa);
use Storable qw(dclone);

use Check;

is Check::address('127.0.0.1'), 0x7f000001, 'a module with C code that links ws2_32';

is sha256_hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', 'Digest::SHA';
is encode('UTF-8', decode('cp1252', "\xe9")), "\xc3\xa9", 'Encode';
is sum(1 .. 4) + floor(2.5), 12, 'List::Util and POSIX';
is inet_ntoa(inet_aton('127.0.0.1')), '127.0.0.1', 'Socket';
is_deeply dclone({ a => [ 1, 2 ] }), { a => [ 1, 2 ] }, 'Storable';

is(threads->create(sub { 'from a thread' })->join, 'from a thread', 'threads');

# sort -r is the build's sort, and an error of Windows' own.
is `(echo a&& echo b)| sort -r`, "b\na\n", 'a pipe, through PERL5SHELL';
is system('exit 3') >> 8, 3, 'the status of a command';

# A child gets each standard handle it inherits, and none in place of another.
my $handle = qq{"$^X" -Mblib -MCheck -e "print Check::has_stderr()"};
is `$handle`, 1, 'a child has STDERR';
open my $stderr, '>&', \*STDERR or die $!;
close STDERR;
my $without = `$handle`;
open STDERR, '>&', $stderr or die $!;
is $without, 0, 'a child has no STDERR where it is closed';

is_deeply [ grep { ($Config{$_} // '') =~ /-gcc-/ } keys %Config ], [], '%Config keeps no compiler in the store';

done_testing;
