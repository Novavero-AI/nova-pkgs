/* Prints the directories OpenSSL looks in for its configuration, for its
 * providers and for its engines. */
#include <openssl/crypto.h>
#include <stdio.h>

int main(void) {
  const int directories[] = {
    OPENSSL_INFO_CONFIG_DIR, OPENSSL_INFO_MODULES_DIR, OPENSSL_INFO_ENGINES_DIR
  };
  for (int i = 0; i < 3; i++) {
    const char *directory = OPENSSL_info(directories[i]);
    puts(directory ? directory : "none");
  }
  return 0;
}
