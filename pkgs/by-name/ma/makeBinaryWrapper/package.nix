# The setup hook whose makeWrapper and wrapProgram make an .exe that starts
# another program with flags and an environment of its own, as nixpkgs'
# makeBinaryWrapper is.  make-binary-wrapper.sh says what they take.
#
#   { stdenv, makeBinaryWrapper }:
#   stdenv.mkDerivation {
#     nativeBuildInputs = [ makeBinaryWrapper ];
#     postInstall = "wrapProgram $out/bin/foo.exe --set FOO bar";
#   }
#
# The stdenv makes its cc with it (../../../stdenv/windows/default.nix), so
# it takes no stdenv: bash is its builder, as it is cc's, and it compiles
# with gcc-native-x86_64's driver.
{
  bash,
  gcc-native-x86_64,
  seedStdenv,
}:
derivation {
  name = "make-binary-wrapper-hook";
  system = "x86_64-windows";
  builder = "${bash}/bin/bash.exe";
  args = [
    "-e"
    ./builder.sh
  ];
  inherit (seedStdenv) applets;
  cc = "${gcc-native-x86_64}/bin/gcc.exe";
  hook = ./make-binary-wrapper.sh;
  launcher = ./launcher.h;
}
