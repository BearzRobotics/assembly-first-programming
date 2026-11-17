# Exercise 2: the scale of a reading (spoilers)

The kettle's first record is `00 00 00 00 66 08 00 00`: dt 0, channel 0, kind 0, and a little-endian 32-bit value `0x00000866` = **2150**; the operator says the first reading was 21.50. The last sample record's value is **9835** and the operator says 98.35. Both ratios are 100: a reading is stored in hundredths [C03].

The marker is different: the record is `f4 01 00 01 07 00 00 00` (dt 500 ms, channel 0, kind **1**, value **7**), and the operator says the button is marker number 7: not divided by 100 [C04]. The stall in the pump file is the record `00 00 00 02 88 13 00 00`: dt 0, kind **2**, value 0x1388 = **5000**, which is the stall's length in milliseconds (5 seconds), again not scaled; the time of every record after it is 5 seconds later than the sum of the deltas alone [C04].
