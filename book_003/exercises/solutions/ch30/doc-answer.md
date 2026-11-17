# Documentation exercise: the order of a manual page's sections

`man 7 man-pages` ("Sections within a manual page") lists the conventional sections and says to "arrange a new manual page so that
sections are placed in the order shown": NAME, LIBRARY, SYNOPSIS, CONFIGURATION, DESCRIPTION, OPTIONS, PARAMETERS, EXIT STATUS,
RETURN VALUE, ERRORS, ENVIRONMENT, FILES, ATTRIBUTES, VERSIONS, STANDARDS, HISTORY, NOTES, CAVEATS, BUGS, EXAMPLES, AUTHORS,
REPORTING BUGS, COPYRIGHT, SEE ALSO.

`man/tally.1` has NAME, SYNOPSIS, DESCRIPTION, OPTIONS, EXIT STATUS, FILES, EXAMPLES, SEE ALSO: a subsequence of that list, in order.
The experiment: swap two sections in a copy (EXIT STATUS before OPTIONS) and the order check fails; `check_ch30.py` does exactly that.
Writing `.SH` in lower case would also be wrong: the convention is upper case.
