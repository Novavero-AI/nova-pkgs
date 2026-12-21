/* right.dll, which imports the second answer.dll.  import-paths.exe calls
   right_now through an import and right_later through a delay import.  */
const char *answer (void);

__declspec (dllexport) const char *
right_now (void)
{
  return answer ();
}

__declspec (dllexport) const char *
right_later (void)
{
  return answer ();
}
