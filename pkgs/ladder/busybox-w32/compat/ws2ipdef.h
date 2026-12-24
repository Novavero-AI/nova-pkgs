/*
 * SPDX-License-Identifier: ZPL-2.1
 * SPDX-FileCopyrightText: 2009-2013 the mingw-w64 project
 *
 * Derived from the mingw-w64 v14.0.0 headers and changed for busybox-w32,
 * 2026-11-07.
 */

/*
 * TinyCC's ws2ipdef.h, and IPV6_V6ONLY as MinGW-w64's headers define it,
 * which busybox-w32 sets.
 */
#include_next <ws2ipdef.h>

#ifndef IPV6_V6ONLY
#define IPV6_V6ONLY 27
#endif
