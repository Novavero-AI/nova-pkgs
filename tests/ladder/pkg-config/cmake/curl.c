/* Says what libcurl has: its version, and that it was built with zlib, brotli
   and Windows' TLS.  */
#include <curl/curl.h>
#include <stdio.h>

int
main (void)
{
  const curl_version_info_data *info;
  CURL *curl;

  if (curl_global_init (CURL_GLOBAL_DEFAULT) != CURLE_OK || (curl = curl_easy_init ()) == NULL)
    return 1;
  info = curl_version_info (CURLVERSION_NOW);
  printf ("libcurl %s, %s, zlib %s, %s\n", info->version, info->ssl_version,
          info->libz_version, info->brotli_version);
  curl_easy_cleanup (curl);
  curl_global_cleanup ();
  return 0;
}
