#!/bin/bash
# calls.sh CLASS METHOD: the call and field-access instructions of one method (javap -c), with the long invokedynamic descriptor shortened
javap -c -p -cp out "$1" | sed -n "/ $2(/,/^\$/p;/ $2\$/,/^\$/p" | grep -E 'invoke|getstatic|putstatic|sipush' | sed 's/:(ILjava.lang.String;)Ljava.lang.String;//'
