{
  file ? "",
}:
let
  pkgs = import <nova-pkgs> { };
  build =
    name: buildCommand:
    pkgs.stdenv.mkDerivation {
      inherit name buildCommand;
    };
in
{
  works = build "works" ''
    echo "built in $NIX_BUILD_TOP" > "$out"
  '';

  reads-your-file = build "reads-your-file" ''
    cat "${file}" > "$out"
  '';

  goes-online = build "goes-online" ''
    "${pkgs.curl}/bin/curl.exe" -sS https://example.com -o "$out"
  '';
}
