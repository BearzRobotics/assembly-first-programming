# page.gdb - catch the moment selfmod makes its freshly decoded page executable and dump that page (section 27.7).
#   gdb -q -batch -x page.gdb --args out/selfmod KEY
# (The dynamic loader calls mprotect too, for its own reasons; the condition keeps only our call,
# whose protection is 5 = PROT_READ|PROT_EXEC.)
# mprotect(addr, len, prot): the first argument, the page's address, is in rdi when the system call starts.
set pagination off
set debuginfod enabled off
catch syscall mprotect
condition 1 $rdx == 5
run
printf "mprotect: length %ld, protection %ld (5 = read+execute)\n", $rsi, $rdx
dump binary memory out/page.bin $rdi $rdi+20
kill
