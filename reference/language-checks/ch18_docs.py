# Chapter 18: in Python the documentation is part of the program. A triple-quoted string right after `def` is the
# function's __doc__, and help() / pydoc show it - the same way man shows a manual page.
def deposit(balance, amount):
    """Return balance + amount.

    Raises ValueError if amount is negative: a deposit never takes money out.

    >>> deposit(100, 10)
    110
    """
    if amount < 0:
        raise ValueError("amount must not be negative")
    return balance + amount

if __name__ == "__main__":
    import pydoc
    print(pydoc.render_doc(deposit, renderer=pydoc.plaintext).strip())
    print("--- and a built-in:")
    print(pydoc.render_doc(len, renderer=pydoc.plaintext).strip())
