# SDL3_mixer, which plays sounds and music with SDL3, built with CMake as
# SDL3_mixer.dll.
#
# It plays WAVE, AIFF, VOC, AU, FLAC, MP3, Ogg Vorbis and MIDI with code of its
# own, MIDI with instruments that the program or the PC has as files.  Opus,
# WavPack, module music (MOD, XM, IT) and the music of game consoles need
# opusfile, wavpack, libxmp and game-music-emu, and MIDI from a SoundFont needs
# FluidSynth.  None of them is in the set.
#
# sdl3 is a propagated input, since SDL_mixer.h includes SDL's headers and
# sdl3-mixer.pc requires sdl3.
{
  stdenv,
  fetchurl,
  cmake,
  sdl3,
}:
let
  version = "3.2.6";
in
stdenv.mkDerivation {
  pname = "sdl3-mixer";
  inherit version;

  src = fetchurl {
    url = "https://github.com/libsdl-org/SDL_mixer/releases/download/release-${version}/SDL3_mixer-${version}.tar.gz";
    sha256 = "21ae2d101350e0aae075383c01a51aa5a66f18bf87181fd83df1707926b50569";
  };

  nativeBuildInputs = [ cmake ];
  propagatedBuildInputs = [ sdl3 ];

  # With SDLMIXER_STRICT, a library that is neither turned off here nor found
  # fails the build.
  cmakeFlags = [
    "-DSDLMIXER_STRICT=ON"
    "-DSDLMIXER_EXAMPLES=OFF"
    "-DSDLMIXER_TESTS=OFF"
    "-DSDLMIXER_FLAC_LIBFLAC=OFF"
    "-DSDLMIXER_GME=OFF"
    "-DSDLMIXER_MIDI_FLUIDSYNTH=OFF"
    "-DSDLMIXER_MOD=OFF"
    "-DSDLMIXER_MP3_MPG123=OFF"
    "-DSDLMIXER_OPUS=OFF"
    "-DSDLMIXER_VORBIS_VORBISFILE=OFF"
    "-DSDLMIXER_WAVPACK=OFF"
  ];

  # The license of the MIDI player it holds from elsewhere, beside its own.  The
  # authors of its FLAC, MP3 and Vorbis decoders ask for none.
  postInstall = ''
    cp ../src/timidity/COPYING "$out/share/licenses/SDL3_mixer/LICENSE.timidity"
  '';

  meta = {
    homepage = "https://github.com/libsdl-org/SDL_mixer";
    description = "SDL audio mixer library for SDL3";
    group = "Games and graphics";
  };
}
