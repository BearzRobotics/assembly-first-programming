/* tab.h - libtab 1.3: a string table with a C ABI.  Ownership rules are in the comments; they are part of the contract. */
#ifndef TAB_H
#define TAB_H
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct tab tab_t;                   /* opaque: the layout is private, so it can change without breaking you */

enum { TAB_OK = 0, TAB_ENOMEM = -1, TAB_ENOTFOUND = -2, TAB_EINVAL = -3, TAB_EFULL = -4 };

typedef struct tab_options {
    size_t size;                            /* sizeof(tab_options) as the CALLER knows it (TAB_OPTIONS_INIT sets it) */
    void *(*alloc)(size_t);                 /* NULL: malloc */
    void (*release)(void *);                /* NULL: free   */
    size_t max_entries;                     /* since 1.1: 0 = unlimited */
} tab_options;
#define TAB_OPTIONS_INIT { sizeof(tab_options), 0, 0, 0 }

typedef struct tab_stats { uint32_t entries; uint32_t bytes; } tab_stats;

typedef int (*tab_visit_fn)(const char *key, const char *value, void *user);

int tab_open(const tab_options *opts, tab_t **out);                 /* opts may be NULL; *out is yours: tab_close it */
void tab_close(tab_t *tab);                                         /* NULL is fine */
int tab_put(tab_t *tab, const char *key, const char *value);        /* copies both strings */
int tab_get(const tab_t *tab, const char *key, const char **value); /* *value is BORROWED: valid until the next put/del/close */
int tab_del(tab_t *tab, const char *key);
size_t tab_count(const tab_t *tab);                                  /* since 1.1 */
int tab_clear(tab_t *tab);                                          /* since 1.3: remove every entry, keep the table */
int tab_foreach(const tab_t *tab, tab_visit_fn visit, void *user);  /* insertion order; stops at the first non-zero result */
int tab_stats_get(const tab_t *tab, tab_stats *out);
const char *tab_strerror(int code);                                 /* static string: never free it */
const char *tab_version(void);

#ifdef __cplusplus
}
#endif
#endif
