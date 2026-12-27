# Crispy Doom, an engine for Doom, Heretic, Hexen and Strife, built with CMake.
# It has no levels of its own: it plays those of a game the player owns, which
# it finds where Steam and GOG install them, or those of freedoom.
#
#   nova-nix build . -A crispy-doom
#   .\result\bin\crispy-doom.exe -iwad C:\Games\Doom\DOOM.WAD
#
# It can use libsamplerate to resample sounds and FluidSynth to play music from
# a SoundFont.  Neither is in the set.
{
  stdenv,
  fetchurl,
  cmake,
  libpng,
  SDL2,
  SDL2_mixer,
  SDL2_net,
}:
let
  version = "7.2";
in
stdenv.mkDerivation {
  pname = "crispy-doom";
  inherit version;

  src = fetchurl {
    url = "https://github.com/fabiangreffrath/crispy-doom/archive/refs/tags/crispy-doom-${version}.tar.gz";
    sha256 = "8fc243bd8c29a17f7e25b5dc367ef93e4d727955d7f731ee4d743eb32445b74c";
  };

  # On Windows it keeps its settings and saved games beside its program, which
  # here is in the store.  This has it keep them in the user's own directory,
  # %APPDATA%\crispy-doom, as it does on other systems.
  postPatch = ''
    substituteInPlace src/m_config.c \
      --replace-fail '#if !defined(_WIN32) || defined(_WIN32_WCE)' '#if 1'
  '';

  nativeBuildInputs = [ cmake ];
  buildInputs = [
    libpng
    SDL2
    SDL2_mixer
    SDL2_net
  ];

  # CMakeLists.txt installs nothing.  These are the programs that Makefile.am
  # installs, where each game's setup program is a copy of the one, which reads
  # the game from its own name.
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share/licenses/crispy-doom"
    for game in doom heretic hexen strife; do
      cp "src/crispy-$game.exe" "$out/bin"
      cp src/crispy-setup.exe "$out/bin/crispy-$game-setup.exe"
    done
    cp src/crispy-server.exe "$out/bin"
    # The license of the reader of directories it holds, beside its own.
    sed '/^\*\//q' ../win32/win_opendir.c > "$out/share/licenses/crispy-doom/LICENSE.win_opendir.c"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$prefix/bin/crispy-doom.exe" -version | grep -F 'Crispy Doom ${version}'
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://fabiangreffrath.github.io/crispy-homepage";
    description = "Limit-removing enhanced-resolution Doom source port based on Chocolate Doom";
    group = "Programs";
    mainProgram = "crispy-doom";
  };
}
