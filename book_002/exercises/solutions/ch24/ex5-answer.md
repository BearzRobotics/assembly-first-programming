# Chapter 24, exercise 5: limits

`probe.py ./out/kvd keys-64`: a value of 64 bytes is stored (`OK`); 65 bytes gives `ERROR 3 value too long`. `probe.py ./out/kvd store-full`: eight different keys are stored; the **ninth**
gives `ERROR 7 store full`; but a SET of an existing key still works when the store is full (the probe's last request overwrites `k0`: `OK`). The WELCOME frame already said the first limit: its last two
payload bytes, `00 40`, are 64 (the "max value" the decoder shows); the second limit is not announced anywhere and was found only by trying. (Evidence: `check_ch24.py`, exercise 5.)
