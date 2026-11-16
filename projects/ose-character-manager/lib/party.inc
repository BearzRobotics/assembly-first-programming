# party.inc - the OSE party stored as COLUMNS (Chapter 16): a structure of arrays built from seven vecs.
# Included with:  .include "party.inc"      after character.inc and vec.inc (it includes neither, so that a program
# that already includes them does not define everything twice).
.intel_syntax noprefix

.ifndef PARTY_INC
.equ PARTY_INC, 1
.include "party_functions.inc"
.endif
