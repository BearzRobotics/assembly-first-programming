/* plugin.c - plugin.dll (Chapter 21): exports two functions; its own import table lists helper.dll. */
#include <windows.h>
int helper_scale(int);
__declspec(dllexport) const char *plugin_name(void) { return "adder"; }
__declspec(dllexport) int plugin_run(int a, int b) { return helper_scale(a + b); }
