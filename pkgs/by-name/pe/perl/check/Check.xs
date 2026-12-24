#define PERL_NO_GET_CONTEXT
#include "EXTERN.h"
#include "perl.h"
#include "XSUB.h"

MODULE = Check  PACKAGE = Check

unsigned long
address(const char *dotted)
  CODE:
    RETVAL = PerlSock_ntohl(PerlSock_inet_addr(dotted));
  OUTPUT:
    RETVAL

int
has_stderr()
  CODE:
    RETVAL = GetStdHandle(STD_ERROR_HANDLE) != NULL;
  OUTPUT:
    RETVAL
