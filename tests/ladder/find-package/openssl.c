/* Asks libcrypto its version and libssl the newest TLS it would speak, with
   neither a certificate nor a connection.  */
#include <openssl/crypto.h>
#include <openssl/ssl.h>
#include <stdio.h>

int
main (void)
{
  SSL_CTX *context = SSL_CTX_new (TLS_client_method ());
  SSL *ssl;

  if (context == NULL || (ssl = SSL_new (context)) == NULL)
    return 1;
  printf ("OpenSSL %s, %s\n", OpenSSL_version (OPENSSL_FULL_VERSION_STRING), SSL_get_version (ssl));
  SSL_free (ssl);
  SSL_CTX_free (context);
  return 0;
}
