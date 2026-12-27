# SPDX-License-Identifier: GPL-3.0-or-later

# NYACC, the parser modules MesCC loads, unpacked from its release.
# guilePath is the directory that goes on GUILE_LOAD_PATH.
{ fetchurl, kaem }:
let
  pname = "nyacc";
  # Mes 0.28 asks for 0.99 or later (configure) and says 3.00.0 works too
  # (INSTALL).  Another version moves the store path of mes, and so of the rungs
  # after it.
  version = "1.09.1";

  src = fetchurl {
    url = "mirror://savannah/nyacc/nyacc-${version}.tar.gz";
    hash = "sha256-DsmuU34NlReBpQ3jx5KayXqFwdS16F5dUVQuN1ECJxc=";
  };

  nyacc = kaem.runCommand "${pname}-${version}" { inherit pname version; } ''
    ungz --file ${src} --output nyacc.tar
    mkdir -p ''${out}/share
    cd ''${out}/share
    untar --file ''${NIX_BUILD_TOP}/nyacc.tar
  '';
in
nyacc
// {
  inherit src;
  guilePath = "${nyacc}/share/${pname}-${version}/module";
}
