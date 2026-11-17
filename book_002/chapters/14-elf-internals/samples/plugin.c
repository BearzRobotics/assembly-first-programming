/* plugin: Chapter 14's independent challenge. Built as a stripped shared object; the reader works out its
   interface from the ELF file alone. Version script: samples/plugin.vers. */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

const char plug_version[] = "plugin 3.1";
int plug_calls;
static double scale = 1.5;

__attribute__((visibility("hidden"))) double apply(double v) { return sqrt(v) * scale; }

int plug_open(void) { plug_calls = 0; return 0; }
double plug_run(double v) { plug_calls++; return apply(v); }
double plug_run_old(double v) { return v; }       /* the old version of plug_run, kept for old callers */
void plug_close(void) { printf("closing after %d calls\n", plug_calls); }

__attribute__((constructor)) static void plug_load(void) { scale = 2.0; }
__attribute__((destructor)) static void plug_unload(void) { plug_calls = -1; }
