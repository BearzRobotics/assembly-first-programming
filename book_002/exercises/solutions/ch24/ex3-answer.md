# Chapter 24, exercise 3: what the sequence number does

`python3 probe.py ./out/kvd seq-echo` sends a GET with seq 200 after a HELLO with seq 1: the answer carries `seq 200`. The server **echoes** the number and **does not check** it: it does
not have to increase, and the same number can be used twice (the checker sends two GETs with seq 5 and gets two answers with seq 5). The client's numbers start at 1 and go up by one;
`kvc` and `kvpclient.py` wrap modulo 256 (the field is one byte). Its use is for a client that has several requests in flight (matching answers to requests); this server answers in order, so it
never needs it. (Evidence: `check_ch24.py`, exercise 3.)
