# GLM, OpenGL Mathematics, a C++ library of the vectors and matrices of
# OpenGL's shading language, built with CMake.  It is headers, with the static
# libglm.a that its CMake package has a program link.
{
  stdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.0.3";
in
stdenv.mkDerivation {
  pname = "glm";
  inherit version;

  src = fetchurl {
    url = "https://github.com/g-truc/glm/archive/refs/tags/${version}.tar.gz";
    name = "glm-${version}.tar.gz";
    sha256 = "6775e47231a446fd086d660ecc18bcd076531cfedd912fbd66e576b118607001";
  };

  nativeBuildInputs = [ cmake ];

  cmakeFlags = [ "-DGLM_BUILD_TESTS=ON" ];

  doCheck = true;
  checkTarget = "test";

  meta = {
    homepage = "https://github.com/g-truc/glm";
    description = "OpenGL Mathematics library for C++";
    group = "Games and graphics";
  };
}
