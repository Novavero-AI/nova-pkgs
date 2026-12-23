#include <stdio.h>
#include "greet.h"

__declspec(dllexport) void greet(void)
{
    printf("Hello from greet.dll!\n");
}
