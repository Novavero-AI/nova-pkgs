#include <curl/curl.h>

int main(int argc, char **argv) {
  CURL *curl = curl_easy_init();
  if (argc < 2 || !curl) return 1;
  curl_easy_setopt(curl, CURLOPT_URL, argv[1]);
  CURLcode result = curl_easy_perform(curl);
  curl_easy_cleanup(curl);
  return result == CURLE_OK ? 0 : 2;
}
