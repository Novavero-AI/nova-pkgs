/* greet.dll, which check.exe delay-loads.  */
__declspec (dllexport) const char *
greet (void)
{
  return "greet";
}
