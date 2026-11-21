"""ex1-cases.py - three cases that the first 55 do not have; each kills one of the mutants of `mutants.py --harder`.
Use: python3 conform.py --extra ../../exercises/solutions/ch31/ex1-cases.py     and     python3 mutants.py --conform --harder --extra <this file>"""
CASES = [
    ("two-trailing-cr", "R8",  [],               b"a\tb\r\r\nc\td\n"),            # only ONE trailing CR is removed
    ("lone-minus",      "R16", ["-r"],           b"-\t1\n12\t2\n"),                # '-' alone is not a number
    ("trailing-ws",     "R15", ["-s", ","],      b"a,b\t\nc,d\n"),                 # only spaces are removed at the end of a line (R15)
]
