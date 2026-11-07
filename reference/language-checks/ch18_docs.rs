//! Chapter 18: Rust documentation comments become HTML with `rustdoc`.

/// Return `balance + amount`.
///
/// # Panics
///
/// Panics if the sum would overflow.
///
/// # Examples
///
/// ```
/// assert_eq!(ch18_docs::deposit(100, 10), 110);
/// ```
pub fn deposit(balance: u32, amount: u32) -> u32 {
    balance + amount
}
