# GNU sed, built by the stdenv's default phases.  The sed a build runs is
# busybox's applet, not this one.
{ stdenv, fetchurl }:
let
  version = "4.10";
in
stdenv.mkDerivation {
  name = "gnused";
  src = fetchurl {
    url = "mirror://gnu/sed/sed-${version}.tar.xz";
    sha256 = "b8e72182b2ec96a3574e2998c47b7aaa64cc20ce000d8e9ac313cc07cecf28c7";
  };

  # Outside the derivation's attributes, so its store path does not hold it.
  passthru = { inherit version; };

  meta = {
    homepage = "https://www.gnu.org/software/sed/";
    description = "GNU stream editor";
    group = "Build tools";
    mainProgram = "sed";
  };
}
