# SDL2_mixer, which plays sounds and music with SDL2, built with CMake as
# SDL2_mixer.dll.
#
# It plays WAVE, FLAC, MP3, Ogg Vorbis and MIDI with code of its own and with
# Windows' MIDI player.  Opus, WavPack and module music (MOD, XM, IT) need
# opusfile, wavpack and libxmp, and MIDI from a SoundFont needs FluidSynth.
# None of them is in the set.
#
# SDL2 is a propagated input, since SDL_mixer.h includes SDL's headers and
# SDL2_mixer.pc requires sdl2, as nixpkgs' recipe has it.
{
  stdenv,
  fetchurl,
  cmake,
  SDL2,
}:
let
  version = "2.8.2";
in
stdenv.mkDerivation {
  pname = "SDL2_mixer";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL_mixer/releases/download/release-${version}/SDL2_mixer-${version}.tar.gz";
    sha256 = "938dff531d00ace2296557a6599abe6f34599e2f34f0a4a08a397e2ccac8b8f7";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [ SDL2 ];

  # SDL2_mixer.pc puts the prefix before each of the directories, which cmake's
  # setup hook gives as absolute paths.
  cmakeFlags = [
    "-DCMAKE_INSTALL_BINDIR=bin"
    "-DCMAKE_INSTALL_INCLUDEDIR=include"
    "-DCMAKE_INSTALL_LIBDIR=lib"
    "-DSDL2MIXER_MIDI_FLUIDSYNTH=OFF"
    "-DSDL2MIXER_MOD=OFF"
    "-DSDL2MIXER_OPUS=OFF"
    "-DSDL2MIXER_SAMPLES=OFF"
    "-DSDL2MIXER_WAVPACK=OFF"
  ];

  # The licence of the MIDI player SDL2_mixer holds from elsewhere, beside its
  # own.  The authors of its FLAC, MP3 and Vorbis decoders ask for none.
  postInstall = ''
    cp ../src/codecs/timidity/COPYING "$out/share/licenses/SDL2_mixer/LICENSE.timidity"
  '';

  meta = {
    homepage = "https://github.com/libsdl-org/SDL_mixer";
    description = "SDL multi-channel audio mixer library";
    group = "Games and graphics";
  };
}
