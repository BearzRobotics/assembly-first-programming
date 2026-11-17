set pagination off
set debuginfod enabled off
catch signal SIGABRT
run
frame function fault.at
p i
p *items.ptr@items.len
frame function fault.main
p arg
p data
x/4dw &data
