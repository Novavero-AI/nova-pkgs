#include <openssl/ssl.h>

int
shim (void)
{
  return OPENSSL_VERSION_MAJOR;
}
