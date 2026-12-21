/* left.dll, installed under lib, which imports the first answer.dll.  */
const char *answer (void);

__declspec (dllexport) const char *
left (void)
{
  return answer ();
}
