/* Shakes hands with itself over TLS, in memory, with a certificate it makes, and
   asks Windows which file it loaded each DLL of OpenSSL from.  */
#include <openssl/evp.h>
#include <openssl/ssl.h>
#include <openssl/x509.h>
#include <stdio.h>
#include <windows.h>

static int
make_certificate (SSL_CTX *server, X509_STORE *trusted)
{
  EVP_PKEY *key = EVP_EC_gen ("P-256");
  X509 *certificate = X509_new ();
  X509_NAME *name;
  int made;

  if (key == NULL || certificate == NULL)
    return 0;
  name = X509_get_subject_name (certificate);
  made = X509_set_version (certificate, X509_VERSION_3)
         && ASN1_INTEGER_set (X509_get_serialNumber (certificate), 1)
         && X509_gmtime_adj (X509_getm_notBefore (certificate), 0)
         && X509_gmtime_adj (X509_getm_notAfter (certificate), 3600)
         && X509_NAME_add_entry_by_txt (name, "CN", MBSTRING_ASC,
                                        (const unsigned char *) "check", -1, -1, 0)
         && X509_set_issuer_name (certificate, name) && X509_set_pubkey (certificate, key)
         && X509_sign (certificate, key, EVP_sha256 ())
         && SSL_CTX_use_certificate (server, certificate) == 1
         && SSL_CTX_use_PrivateKey (server, key) == 1
         && X509_STORE_add_cert (trusted, certificate) == 1;
  X509_free (certificate);
  EVP_PKEY_free (key);
  return made;
}

static int
print_file (const char *dll)
{
  char path[MAX_PATH];
  HMODULE module = GetModuleHandleA (dll);

  return module != NULL && GetModuleFileNameA (module, path, sizeof path) != 0
         && printf (" %s", path) > 0;
}

int
main (void)
{
  SSL_CTX *server = SSL_CTX_new (TLS_server_method ());
  SSL_CTX *client = SSL_CTX_new (TLS_client_method ());
  SSL *near_end, *far_end;
  BIO *near_bio, *far_bio;
  int near_done = 0, far_done = 0;

  if (server == NULL || client == NULL
      || !make_certificate (server, SSL_CTX_get_cert_store (client)))
    return 1;
  SSL_CTX_set_verify (client, SSL_VERIFY_PEER, NULL);
  near_end = SSL_new (client);
  far_end = SSL_new (server);
  if (near_end == NULL || far_end == NULL || BIO_new_bio_pair (&near_bio, 0, &far_bio, 0) != 1)
    return 1;
  SSL_set_bio (near_end, near_bio, near_bio);
  SSL_set_bio (far_end, far_bio, far_bio);
  /* Each turn lets both ends read what the other has written.  */
  for (int turn = 0; turn < 10 && (near_done != 1 || far_done != 1); turn++)
    {
      near_done = SSL_connect (near_end);
      far_done = SSL_accept (far_end);
    }
  if (near_done != 1 || far_done != 1 || SSL_get_verify_result (near_end) != X509_V_OK)
    return 1;
  printf ("%s, built for %s, %s with %s, from", OpenSSL_version (OPENSSL_VERSION_STRING),
          OPENSSL_VERSION_STR, SSL_get_version (near_end), SSL_get_cipher_name (near_end));
  if (!print_file ("libssl-3-x64.dll") || !print_file ("libcrypto-3-x64.dll"))
    return 1;
  printf ("\n");
  SSL_free (near_end);
  SSL_free (far_end);
  SSL_CTX_free (server);
  SSL_CTX_free (client);
  return 0;
}
