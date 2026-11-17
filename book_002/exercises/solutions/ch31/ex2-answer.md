# Chapter 31, exercise 2: six scenarios

Reasoning only: no scenario is declared lawful or unlawful. "Open question" is the one of the five questions of section 31.2 that the scenario leaves unanswered.

| | scenario | open question(s) | where to look in the chapter | ask a lawyer? |
|---|---|---|---|---|
| A | disassemble a program you bought, to write a compatible reader for its file format | 2 (the licence terms; any protection on the program), 3 (is the reader independent and does it copy expression?), 4 (country) | 31.3 (117, 107, Sega, EU Art. 5(3) and 6, UK 50B), 31.4 (contract terms), 31.5 | Before you publish or sell the reader, or if the licence forbids it and you are in a place where that matters: yes |
| B | port-scan a stranger's server because you are curious | 2 and 5: you have no authorization from the owner | 31.6 (the CFAA text; *Van Buren* is about a user who already had access; the lab rule of the book) | Do not do it. If it has already happened, before any contact with the owner: yes |
| C | analyse a malware sample from a public feed in an isolated machine | 1 (where did the sample come from, and under what terms of the feed?), 2 (the machine and network are yours), 5 (do you share what you find?) | 31.3 to 31.6; Chapter 26's safe-handling rules; 31.7 if you publish | If you publish, redistribute the sample, or the feed's terms are unclear: yes |
| D | extract the key from a device you own, to run your own firmware | 2 (is there a technological measure that controls access? the licence of the firmware), 3 (a key is a protection: circumvention rather than study), 4 | 31.5 (1201(a)(1)(A), 1201(f), the 2023 exemptions and their limit: "not a safe harbor"), 31.4 | Yes, before you start: this is a circumvention question |
| E | publish a patch that disables a licence check | 2 and 3: circumvention and distribution of the means | 31.5 (§ 1201(a)(2) is about the *means*: "manufacture, import, offer to the public, provide, or otherwise traffic in any technology" designed for circumventing; I did not work through its conditions: **not verified**), 31.4, 31.11 | Yes |
| F | find a flaw in an open-source library | 2 (licence: usually permissive, as curl's `COPYING`), 3 and 5 (disclosure) | 31.7 (CERT guide, Project Zero policy, the template), 31.9 | Not usually for reporting a flaw you found in your own use; yes if you tested someone else's deployment, or if a vendor threatens |

In all six, the written scope (31.13) comes first; the answers differ in which questions are open and in how soon a lawyer is needed.

```quotes
us-17usc1201.htm | No person shall circumvent a technological measure that effectively controls access to a work protected under this title
us-37cfr201.40.xml | eligibility for that exemption is not a safe harbor from, or defense to, liability under other applicable laws
us-17usc1201.htm | No person shall manufacture, import, offer to the public, provide, or otherwise traffic in any technology, product, service, device, component, or part thereof
us-18usc1030.htm | intentionally accesses a computer without authorization or exceeds authorized access, and thereby obtains
```
