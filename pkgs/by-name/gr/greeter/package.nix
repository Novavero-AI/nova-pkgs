# A program that links libgreet -- the proof of inputs.  nova-nix must build
# libgreet first, then build greeter with libgreet's include/ on CPPFLAGS and
# lib/ on LDFLAGS so the compiler finds greet.h and the linker resolves -lgreet.
# This is one package depending on another package nova-nix built from source.
#
# The makefile's prefix is /usr/local unless given one, so the package
# gives it the output.
{ nuStdenv, libgreet }:
nuStdenv.mkDerivation {
  name = "greeter";
  src = ./src;
  buildInputs = [ libgreet ];
  installPhase.flags = [ "prefix=$(out)" ];
}
