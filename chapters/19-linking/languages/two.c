static int helper(int x) { return x * 2; }   /* local to this file */
int visible(int x) { return helper(x) + 1; } /* exported */
