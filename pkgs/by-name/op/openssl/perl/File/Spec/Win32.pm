package File::Spec::Win32;

# Stands in for perl's own class of this name in OpenSSL's build, for which
# PERL5LIB has every perl find it first.  File::Spec then writes paths with forward
# slashes, C:/dir/file, as its class for Cygwin does.  OpenSSL's build for MinGW is
# for such a perl, since its makefile is in the language of a Unix shell.
#
# The rest is as in perl's class, since Configure and the tests see a perl of
# Windows: dir/.. is taken out of a path, a drive is a volume, and the null device
# is nul.

use strict;
use warnings;
use File::Spec::Cygwin;

our @ISA = ('File::Spec::Cygwin');

sub canonpath {
    my ($self, $path) = @_;
    return unless defined $path;
    $path = $self->SUPER::canonpath($path);
    1 while $path =~ s{(^|/)(?!\.\.?/)[^/:]+/\.\.(?:/|\z)}{$1};
    $path =~ s{(?<=[^/:])/\z}{};
    return length $path ? $path : '.';
}

sub splitpath {
    my ($self, $path, $nofile) = @_;
    my $volume = $path =~ s{^([A-Za-z]:)}{} ? $1 : '';
    my (undef, $directory, $file) = $self->SUPER::splitpath($path, $nofile);
    return ($volume, $directory, $file);
}

sub catpath {
    my ($self, $volume, $directory, $file) = @_;
    return ($volume // '') . $self->SUPER::catpath('', $directory, $file);
}

sub devnull { return 'nul' }

1;
