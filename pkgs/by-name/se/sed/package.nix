# GNU sed: configure, make and make install, from a .tar.xz, which busybox's
# tar reads.
{ nuStdenv, fetchurl }:
nuStdenv.mkDerivation {
  name = "sed";
  src = fetchurl {
    url = "mirror://gnu/sed/sed-4.10.tar.xz";
    sha256 = "b8e72182b2ec96a3574e2998c47b7aaa64cc20ce000d8e9ac313cc07cecf28c7";
  };
}
