#include <stdio.h>

__declspec(dllexport) void hello(void)
{
    puts("hello from library");
}
