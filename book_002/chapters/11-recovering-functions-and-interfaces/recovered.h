/* recovered.h - what Chapters 10 and 11 recovered about curl 8.23.0, written the way an analyst would hand it over:
 * only what the evidence supports, types as general as the evidence allows, names that say what the function DOES.
 * Every declaration cites its evidence. compare_header.py scores it against curl's own headers. */
#include <stddef.h>
#include <stdbool.h>

/* --- the URL parser (§11.4) ------------------------------------------------------------------------------------------
 * 4 arguments: rdi, esi, rdx, ecx are read before they are written; rdi is dereferenced (a handle), rdx is passed on to
 * strlen/strchr (text), esi is compared with small numbers (a part selector), ecx is tested bit by bit (flags).
 * The result is tested against small non-negative numbers by every caller: an error code, 0 = success. */
int curl_url_set(void *handle, int part_selector, const char *text, unsigned int flags);

/* --- the error text table (Chapter 10, §10.9) --------------------------------------------------------------------------
 * one argument (edi, bounds-checked against 0x65); the result is a pointer to text in .rodata. */
const char *curl_easy_strerror(int code);

/* --- the three callbacks the tool installs (§11.5) -------------------------------------------------------------------
 * Found as the targets of lea instructions in the option-setting function; the shapes come from how libcurl calls them
 * (four arguments, pointer + two sizes + a context pointer, result compared with the byte count) and are confirmed by the
 * documentation of CURLOPT_WRITEFUNCTION / CURLOPT_READFUNCTION / CURLOPT_XFERINFOFUNCTION. */
size_t tool_write_cb(char *data, size_t size, size_t count, void *context);
size_t tool_read_cb(char *buffer, size_t size, size_t count, void *context);
int    tool_progress_cb(void *context, long download_total, long download_now, long upload_total, long upload_now);

/* --- the request builder, reached through the protocol table (§11.6) -----------------------------------------------
 * Called as  call rax  with rdi = the transfer, rsi = the address of a one-byte flag; the result is tested for zero. */
int Curl_http(void *transfer, bool *done);

/* --- the protocol table: 17 pointer slots (§11.6) ---------------------------------------------------------------------
 * The table the HTTP entry points to has 17 slots, 8 of them filled (0, 1, 2, 8, 10, 12, 13 and 16). Slot 1 is the one
 * the transfer state machine calls to start the request: the do_it of its own naming. The roles of the others are guesses from
 * the names of the functions in them (they come from the answer key; in a stripped program you name them from what they do). */
struct protocol_ops {
    int (*setup_connection)(void *transfer, void *connection);                   /* slot  0 */
    int (*do_it)(void *transfer, bool *done);                                    /* slot  1: Curl_http */
    int (*done)(void *transfer, int status, bool premature);                     /* slot  2 */
    void *slot3, *slot4, *slot5, *slot6, *slot7;                                 /* NULL for HTTP */
    int (*doing_pollset)(void *transfer, void *pollset);                         /* slot  8 */
    void *slot9;
    int (*perform_pollset)(void *transfer, void *pollset);                       /* slot 10 */
    void *slot11;
    int (*write_response)(void *transfer, const char *data, size_t length, bool last);          /* slot 12 */
    int (*write_response_header)(void *transfer, const char *header, size_t length, bool last); /* slot 13 */
    void *slot14, *slot15;
    int (*follow)(void *transfer, const char *new_url, unsigned int type);       /* slot 16 */
};
