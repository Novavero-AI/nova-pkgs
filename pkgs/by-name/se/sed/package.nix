# GNU sed through the stdenv -- the generalization proof.  A second,
# different package (and a .tar.xz, exercising the xz decompression of
# busybox's tar), built with the same two-line mkDerivation as hello.  If
# this works with no new machinery, nova-nix has a real stdenv, not a hello
# special-case.
{ stdenv, fetchurl }:
let
  version = "4.10";
in
stdenv.mkDerivation {
  name = "sed";
  src = fetchurl {
    url = "mirror://gnu/sed/sed-${version}.tar.xz";
    sha256 = "b8e72182b2ec96a3574e2998c47b7aaa64cc20ce000d8e9ac313cc07cecf28c7";
  };

  # Outside the derivation's attributes, so its store path does not hold it.
  passthru = { inherit version; };

  meta = {
    homepage = "https://www.gnu.org/software/sed/";
    description = "GNU stream editor";
    mainProgram = "sed";
  };
}
