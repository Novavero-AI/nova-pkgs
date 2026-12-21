/* plugin.dll, which import-paths.exe loads by its name with LoadLibrary and
   after.exe imports.  */
__declspec (dllexport) const char *
plugin (void)
{
  return "plugin";
}
