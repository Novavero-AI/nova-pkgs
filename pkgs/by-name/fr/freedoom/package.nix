# Freedoom, a free game for Doom's engine: levels, monsters, graphics and music,
# with the programs freedoom1 and freedoom2, which play its two parts with
# Crispy Doom.  In Freedoom's own installation the two are scripts that look for
# an engine in PATH.
#
#   nova-nix profile add . -A freedoom
#   freedoom1
#
# The two parts are the release's files, not made from their source here: that
# needs DeuTex and Pillow, which are not in the set.  They are data the engine
# reads, and hold no program.
{
  stdenv,
  fetchzip,
  makeBinaryWrapper,
  crispy-doom,
}:
let
  version = "0.13.0";
in
stdenv.mkDerivation {
  pname = "freedoom";
  inherit version;

  src = fetchzip {
    url = "https://github.com/freedoom/freedoom/releases/download/v${version}/freedoom-${version}.zip";
    hash = "sha256-ieYfr4TYVRGUVriK/duN+iOlr8oAIAxz4IfnbG4hOis=";
  };

  nativeBuildInputs = [ makeBinaryWrapper ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share/games/doom" "$out/share/doc/freedoom"
    cp freedoom{1,2}.wad "$out/share/games/doom"
    cp CREDITS*.txt *.html *.pdf "$out/share/doc/freedoom"
    for part in 1 2; do
      makeWrapper "${crispy-doom}/bin/crispy-doom.exe" "$out/bin/freedoom$part.exe" \
        --add-flag -iwad --add-flag "$out/share/games/doom/freedoom$part.wad"
    done
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    for part in 1 2; do
      "$prefix/bin/freedoom$part.exe" -version | grep -F 'Crispy Doom ${crispy-doom.version}'
    done
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://freedoom.github.io";
    description = "Game based on the Doom engine";
    group = "Programs";
    mainProgram = "freedoom1";
  };
}
