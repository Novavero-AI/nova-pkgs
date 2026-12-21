/* hello.dll, imported by check.exe at load time.  */
__declspec (dllexport) const char *
hello (void)
{
  return "hello";
}
