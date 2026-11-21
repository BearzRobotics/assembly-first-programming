/* ntdirect.c - the two error vocabularies of Windows. KERNEL32's CloseHandle reports success as a BOOL and failure as FALSE plus a
   Win32 error code (GetLastError); NTDLL's NtClose, which CloseHandle calls, returns an NTSTATUS. The program closes an event
   handle through NTDLL, then closes the same (now invalid) handle again through both layers. MinGW-w64 gcc, -O0. */
#include <windows.h>
#include <stdio.h>

typedef LONG NTSTATUS_T;
typedef NTSTATUS_T (NTAPI *nt_close_fn)(HANDLE);
typedef ULONG (NTAPI *status_to_dos_fn)(NTSTATUS_T);

int main(void)
{
    HMODULE nt = GetModuleHandleA("ntdll.dll");
    nt_close_fn NtCloseFn = (nt_close_fn)(void *)GetProcAddress(nt, "NtClose");
    status_to_dos_fn ToDos = (status_to_dos_fn)(void *)GetProcAddress(nt, "RtlNtStatusToDosError");
    HANDLE e = CreateEventW(NULL, TRUE, FALSE, NULL);
    NTSTATUS_T s1 = NtCloseFn(e);
    printf("NtClose(event) -> NTSTATUS 0x%08lX\n", (unsigned long)s1);
    NTSTATUS_T s2 = NtCloseFn(e);
    printf("NtClose(same handle again) -> NTSTATUS 0x%08lX, which RtlNtStatusToDosError maps to Win32 error %lu\n", (unsigned long)s2, ToDos(s2));
    SetLastError(0);
    BOOL ok = CloseHandle(e);
    printf("CloseHandle(same handle again) -> %s, GetLastError() = %lu\n", ok ? "TRUE" : "FALSE", GetLastError());
    return 0;
}
