# Scoping memo: restore the backups of a network-attached device (example)

(An example for the challenge of Chapter 32. It says what I would do before starting; it does not say the project is lawful.)

## 1. Goal
Read the backup file the device produces, so that a program of my own can restore my backups if the vendor's software is no longer available. Not a copy of the vendor's software.

## 2. What I have
One device I bought new (receipt kept) and its firmware as installed. The licence terms I read: the end-user agreement shown at setup (I will quote the clauses about copying and about reverse engineering, if any, in the record); the vendor's web site, which I searched for a format description on the date of this memo (none found). The firmware has no encryption or signature that restricts reading the backup file: if I find one, I stop (section 9).

## 3. What I will do, and will not do
Do: create backups on my own device, study the files as bytes (Chapter 24), and write a specification of the format. Not do: decrypt anything, circumvent any protection, disassemble more of the firmware than a question about the format needs, test on anyone else's device, publish the vendor's code or a backup that holds my data.

## 4. Sources of information
The backup files I make; the device's observable behaviour when it restores; public documentation if I find any. Not used: a leaked specification or someone else's disassembly.

## 5. The five questions
1. A lawfully bought device and its firmware. 2. Terms of the agreement (to be read and quoted), no protection met. 3. A reader/writer for the format, an independent program from a specification of behaviour; I will publish the specification and the program, not the vendor's code. 4. I am in <my country>, the vendor in <its country>: texts read for the US, EU, UK in Chapter 32; others not verified. 5. A lawyer before publication; the vendor if I find a flaw.

## 6. Records I will keep
A dated log of every experiment; the specification with its versions; the implementation record (Chapter 31's form) with hashes; the licence text I read, with the date.

## 7. Questions for a lawyer
Does the agreement restrict what I plan to do, and is that restriction enforceable where I live? May I publish the specification? Does restoring my own backups with my own program raise any issue under the law of my country?

## 8. Stop conditions
The backup is encrypted or signed; the agreement forbids the activity in terms I do not understand; the device needs an account or network service I do not own; I find a vulnerability (then the disclosure path, Chapter 32 section 32.7, comes first); I receive a letter.
