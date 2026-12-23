@echo off
rem nova-nix build, with the errors of a nuStdenv phase placed in the Nix file the
rem phase is written in.  Takes what nova-nix build takes:
rem
rem   tools\nu-stdenv-build tests/nu-stdenv/interop -A program --no-link
setlocal
set "nushell="
for /f "delims=" %%i in ('nova-nix build "%~dp0.." -A nushell-minimal --no-link 2^>nul') do set "nushell=%%i"
if not exist "%nushell%\bin\nu.exe" (
  echo nu-stdenv-build: nova-nix build . -A nushell-minimal gave no Nushell 1>&2
  exit /b 1
)
"%nushell%\bin\nu.exe" --no-config-file "%~dp0nu-stdenv-build.nu" %*
exit /b %errorlevel%
