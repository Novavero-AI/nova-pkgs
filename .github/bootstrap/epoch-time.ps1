# Shows that msvcrt gives -1 as the time of a file dated one second after
# 1970 began, UTC, as the store dates every file, in this machine's time
# zone, and fails if it gives any other.  The Stdenv stage runs it after
# setting a time zone west of UTC, where msvcrt converts that time to a
# local one in 1969, which it cannot represent: GNU make, on msvcrt, reads
# the time of each file in the store there, so the stage's check that
# make prints no "Timestamp out of range" is one that can fail.  A file
# dated 2020 is read first, so a -1 is msvcrt's answer and not a misread
# of its result.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class Msvcrt {
    [DllImport("msvcrt.dll", EntryPoint = "_wstat64", CharSet = CharSet.Unicode, CallingConvention = CallingConvention.Cdecl)]
    public static extern int Stat64(string path, byte[] buffer);
}
'@

# struct _stat64 on 64-bit Windows takes 56 bytes, with st_mtime, a 64-bit
# count of seconds, at byte 40; the buffer has room to spare.
$statBufferSize = 64
$mtimeOffset = 40

function Get-MsvcrtTime([string]$path) {
  $buffer = New-Object byte[] $statBufferSize
  if ([Msvcrt]::Stat64($path, $buffer) -ne 0) { throw "msvcrt could not stat $path" }
  [BitConverter]::ToInt64($buffer, $mtimeOffset)
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $dir)
try {
  $file = Join-Path $dir 'dated'
  Set-Content -LiteralPath $file -Value ''
  $item = Get-Item -LiteralPath $file

  $item.LastWriteTimeUtc = [DateTime]::new(2020, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
  $control = Get-MsvcrtTime $file
  if ($control -ne 1577836800) { throw "msvcrt gives $control, not 1577836800, as the time of a file dated 2020-01-01T00:00:00Z" }

  $item.LastWriteTimeUtc = [DateTime]::new(1970, 1, 1, 0, 0, 1, [DateTimeKind]::Utc)
  $store = Get-MsvcrtTime $file
  if ($store -ne -1) { throw "msvcrt gives $store, not -1, as the time of a file dated 1970-01-01T00:00:01Z in $((Get-TimeZone).Id)" }
  "msvcrt gives -1 as the time of a file dated 1970-01-01T00:00:01Z in $((Get-TimeZone).Id)"
} finally {
  Remove-Item -LiteralPath $dir -Recurse -Force
}
