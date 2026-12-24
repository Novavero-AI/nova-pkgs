#ifndef GREET_H
#define GREET_H

#ifdef GREET_BUILDING
#define GREET_API __declspec(dllexport)
#else
#define GREET_API __declspec(dllimport)
#endif

/* Returns a greeting string. */
GREET_API const char *greet(void);

#endif /* GREET_H */
