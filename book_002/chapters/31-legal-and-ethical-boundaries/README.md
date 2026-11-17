# Chapter 31 — Legal and Ethical Boundaries

<!-- diagrams: 3 -->

**Prerequisites:** Book 2, Chapters 27 to 30 of this part (clean-room principles, the clean-room workflow, behavioural specifications, [building an independent implementation](../30-building-an-independent-implementation/README.md)), and the rule of the whole book: we investigate programs we wrote, or programs we are allowed to investigate.

> **This chapter is not legal advice, and I am not a lawyer.** It is a reading guide written by an engineer who read the primary texts listed below on 17 November 2026. Laws are amended, courts decide new cases, jurisdictions differ, and the facts of your situation decide which rule applies. Nothing here tells you that something is lawful or unlawful. Its job is to teach you which questions to ask, where the texts are, and when to stop and ask a lawyer. If a statement below is not tied to a source I actually read, the text says **not verified**.

**By the end of this chapter you can:**
- Ask the five questions that decide most of what you may do with a program, before you open it.
- Find and read the primary texts on copyright, contracts, anti-circumvention, computer-access law and disclosure, and say what a given sentence does and does not say.
- Tell apart **what the law says**, **what a contract says**, **what a policy says** and **what ethics asks**, and see that a yes from one is not a yes from the others.
- Plan an investigation with a written scope, a record of what you used, and a disclosure path.
- Recognise the situations where you must stop and consult a qualified lawyer.

## 31.1 What this chapter is, and how it is checked

Every quotation of a statute, directive or court opinion below is checked by the book's tests against a copy kept in `reference/manuals/legal/`: the marker before each quotation runs `quote.py`, which fails if the words are not in the cached file. That proves the quotation is faithful to the copy; it does not prove the copy is current or that I understood the text. The sources, with the dates I fetched them:

| source | what I read |
|---|---|
| 17 U.S.C. §§ 107, 117, 1201 (US Code, 2023 edition, govinfo) | fair use; copies by owners of programs; anti-circumvention, including (f) reverse engineering and (j) security testing |
| 37 C.F.R. § 201.40 (CFR, 2023 edition, govinfo) | the exemptions to § 1201, including good-faith security research. This is the 2023 volume: the exemptions are re-decided every three years, so check the current text. |
| 18 U.S.C. § 1030 (US Code, 2023 edition, govinfo) | the Computer Fraud and Abuse Act |
| *Van Buren v. United States*, 593 U.S. ___ (2021), slip opinion | what "exceeds authorized access" means |
| *Sega Enterprises Ltd. v. Accolade, Inc.*, 977 F.2d 1510 (9th Cir. 1992) | disassembly and fair use |
| US Department of Justice press release of 19 May 2022 | its charging policy for good-faith security research |
| Directive 2009/24/EC (Official Journal L 111, 5.5.2009), Articles 5, 6, 8 and 9 | the EU's computer-program directive |
| Copyright, Designs and Patents Act 1988, section 50B (legislation.gov.uk) | the UK's decompilation exception |
| the CERT Guide to Coordinated Vulnerability Disclosure and Project Zero's disclosure policy | disclosure practice. Fetched, **not** stored in the repository (I did not check their licences), so their quotations are not machine-checked. |

Think of the sources as layers. Each can say no; none of them can say yes on behalf of the others:

```text
   what you want to do
      |
      +-- copyright and its exceptions        what the law says about copies          31.3
      +-- anti-circumvention                  what it says about protections          31.5
      +-- computer-access law                 whose machine, whose permission         31.6
      +-- contracts and licences              what you agreed to                      31.4
      +-- policies (employer, platform, ...)  what a third party requires of you      31.7
      +-- ethics                              what you owe people who are no party    31.9
      |
      v
   allowed only if every layer that applies allows it, and you have the facts to say so
```

What I did **not** read: ISO/IEC 29147 and 30111 (paid standards), the national laws that implement the EU directive, any law outside the United States, the European Union and the United Kingdom, any court opinion other than the two above, and any licence or contract of a real product. Where the chapter needs one of them, it says **not verified**.

## 31.2 Five questions before you open a binary

Most of what follows is a way of answering these, in this order:

```text
   1. WHAT do I have?        a copy I own or license? a copy someone lent me? a file taken
                             from a service? -> where did the bytes come from
   2. WHAT may I do with it? the licence and any terms; any access control on it;
                             whose machine it runs on; whose data is in it
   3. WHAT will I do with    study it? write a compatible program? publish what I found?
      what I learn?          report a flaw? sell something? -> the purpose changes the answer
   4. WHERE am I, and where  jurisdiction of the reader, the author, the vendor, the server
      are the others?
   5. WHO must know?         the owner (authorization before, disclosure after), an employer,
                             a lawyer, a coordinator
   ----------------------------------------------------------------------------------------
   any answer you cannot give from a text you have read:  STOP, write it down, ask
```

The diagram is a checklist, not a decision tree. Two people with the same binary and different answers to questions 1 and 3 can be in different positions, so a written scope (§31.13) comes before the first command.

## 31.3 Copyright: the copies you make, and what the texts say about studying

Running a program loads a copy of it into memory; disassembling it produces text derived from it; a decompiler produces more. That is a technical fact, and it is why copyright law, which regulates copying, is where this subject starts. What the texts I read say:

**The owner of a copy (United States).** Section 117 says that making another copy of a program is not an infringement in one case relevant here:

<!-- expect: python3 -I quote.py us-17usc117.htm 'it is not an infringement for the owner of a copy of a computer program to make or authorize the making of another copy or adaptation of that computer program' => it is not an infringement for the owner of a copy of a computer program to make or authorize the making of another copy or adaptation of that computer program -->
> it is not an infringement for the owner of a copy of a computer program to make or authorize the making of another copy or adaptation of that computer program
> (17 U.S.C. § 117(a))

provided, among other conditions, that the copy is

<!-- expect: python3 -I quote.py us-17usc117.htm 'created as an essential step in the utilization of the computer program in conjunction with a machine and that it is used in no other manner' => created as an essential step in the utilization of the computer program in conjunction with a machine and that it is used in no other manner -->
> created as an essential step in the utilization of the computer program in conjunction with a machine and that it is used in no other manner
> (§ 117(a)(1))

I read this as being about *using* the program. Whether studying a program by disassembly is such a use is not something the text answers; I did not find it in the sentence above, and I did not read a source that says so. **Not verified.**

**Fair use (United States).** Section 107 lists factors a court weighs. Two of them:

<!-- expect: python3 -I quote.py us-17usc107.htm 'the purpose and character of the use, including whether such use is of a commercial nature or is for nonprofit educational purposes' => the purpose and character of the use, including whether such use is of a commercial nature or is for nonprofit educational purposes -->
> the purpose and character of the use, including whether such use is of a commercial nature or is for nonprofit educational purposes
> (17 U.S.C. § 107(1))

<!-- expect: python3 -I quote.py us-17usc107.htm 'the effect of the use upon the potential market for or value of the copyrighted work' => the effect of the use upon the potential market for or value of the copyrighted work -->
> the effect of the use upon the potential market for or value of the copyrighted work
> (17 U.S.C. § 107(4))

**One court, on disassembly.** In *Sega v. Accolade* (9th Circuit, 1992) a game publisher, Accolade, disassembled software of the console maker Sega. The court describes its reason for wanting access:

<!-- expect: python3 -I quote.py sega-v-accolade-1992.html 'in order to determine how to make its cartridges compatible with the Genesis console' => in order to determine how to make its cartridges compatible with the Genesis console -->
> in order to determine how to make its cartridges compatible with the Genesis console
> (Sega v. Accolade, part D)

and concludes:

<!-- expect: python3 -I quote.py sega-v-accolade-1992.html 'Where there is good reason for studying or examining the unprotected aspects of a copyrighted computer program, disassembly for purposes of such study or examination constitutes a fair use' => Where there is good reason for studying or examining the unprotected aspects of a copyrighted computer program, disassembly for purposes of such study or examination constitutes a fair use -->
> Where there is good reason for studying or examining the unprotected aspects of a copyrighted computer program, disassembly for purposes of such study or examination constitutes a fair use
> (Sega v. Accolade, 977 F.2d 1510 (9th Cir. 1992), part D)

It also states the premise: copyright is meant to leave some things free.

<!-- expect: python3 -I quote.py sega-v-accolade-1992.html 'leaving the ideas, facts, and functional concepts in the public domain for others to build on' => leaving the ideas, facts, and functional concepts in the public domain for others to build on -->
> leaving the ideas, facts, and functional concepts in the public domain for others to build on
> (same opinion)

This is one court of appeals, in one circuit, on the facts of one case decided in 1992, and its passage turns on the words *good reason* and on disassembly being the only means of access. I did not read how other courts have treated it. Do not read it as a rule that disassembly is lawful.

**The European Union.** Directive 2009/24/EC has an exception for observing a program while using it:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'to observe, study or test the functioning of the program in order to determine the ideas and principles which underlie any element of the program' => to observe, study or test the functioning of the program in order to determine the ideas and principles which underlie any element of the program -->
> to observe, study or test the functioning of the program in order to determine the ideas and principles which underlie any element of the program
> (Directive 2009/24/EC, Article 5(3))

and a narrower one for decompilation, with conditions. The first sentence of Article 6(1) says when authorisation is not required:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'indispensable to obtain the information necessary to achieve the interoperability of an independently created computer program with other programs' => indispensable to obtain the information necessary to achieve the interoperability of an independently created computer program with other programs -->
> indispensable to obtain the information necessary to achieve the interoperability of an independently created computer program with other programs
> (Directive 2009/24/EC, Article 6(1))

and its conditions include that the information was not already available, and that the acts are limited:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'the information necessary to achieve interoperability has not previously been readily available to the persons referred to in point (a)' => the information necessary to achieve interoperability has not previously been readily available to the persons referred to in point (a) -->
> the information necessary to achieve interoperability has not previously been readily available to the persons referred to in point (a)
> (Article 6(1)(b))

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'those acts are confined to the parts of the original program which are necessary in order to achieve interoperability' => those acts are confined to the parts of the original program which are necessary in order to achieve interoperability -->
> those acts are confined to the parts of the original program which are necessary in order to achieve interoperability
> (Article 6(1)(c))

Article 6(2) limits what you may then do with what you learn. Among other limits, the information may not be used:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'to be used for the development, production or marketing of a computer program substantially similar in its expression, or for any other act which infringes copyright' => to be used for the development, production or marketing of a computer program substantially similar in its expression, or for any other act which infringes copyright -->
> to be used for the development, production or marketing of a computer program substantially similar in its expression, or for any other act which infringes copyright
> (Article 6(2)(c))

That sentence is a reason to keep *observing* and *writing* apart, as the clean-room procedure of this part does: an implementation that copies expression is outside the exception, however it was reached. The directive's own Article 9 shows where the detail lives:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'Member States shall communicate to the Commission the provisions of national law adopted in the field governed by this Directive' => Member States shall communicate to the Commission the provisions of national law adopted in the field governed by this Directive -->
> Member States shall communicate to the Commission the provisions of national law adopted in the field governed by this Directive
> (Directive 2009/24/EC, Article 9)

so the text that applies to you in a given country is that country's national law, **which I did not read. Not verified** for any particular country.

**The United Kingdom.** Section 50B of the 1988 Act has its own decompilation exception, with its own conditions:

<!-- expect: python3 -I quote.py uk-cdpa-1988-s50B.html 'It is not an infringement of copyright for a lawful user of a copy of a computer program expressed in a low level language' => It is not an infringement of copyright for a lawful user of a copy of a computer program expressed in a low level language -->
> It is not an infringement of copyright for a lawful user of a copy of a computer program expressed in a low level language
> (CDPA 1988, s. 50B(1))

<!-- expect: python3 -I quote.py uk-cdpa-1988-s50B.html 'uses the information to create a program which is substantially similar in its expression to the program decompiled or to do any act restricted by copyright' => uses the information to create a program which is substantially similar in its expression to the program decompiled or to do any act restricted by copyright -->
> uses the information to create a program which is substantially similar in its expression to the program decompiled or to do any act restricted by copyright
> (s. 50B(3)(d))

The site that carries the text warns that revised legislation can be out of date:

<!-- expect: python3 -I quote.py uk-cdpa-1988-s50B.html 'Revised legislation carried on this site may not be fully up to date' => Revised legislation carried on this site may not be fully up to date -->
> Revised legislation carried on this site may not be fully up to date
> (legislation.gov.uk notice on the page)

**Put side by side**, using only the texts above:

| | United States (17 U.S.C., *Sega*) | European Union (Dir. 2009/24/EC) | United Kingdom (CDPA s. 50B) |
|---|---|---|---|
| who | owner of a copy (§ 117); under § 107 a court weighs factors | a person with a right to use a copy, or acting for one (Art. 6(1)(a)) | a lawful user (s. 50B(1)) |
| purpose | studying, in *Sega* for compatibility; § 107 factors | interoperability of an independently created program (Art. 6(1)); observing and testing (Art. 5(3)) | an independent program that can operate with the decompiled one (s. 50B(2)(a)) |
| limit on the information | decided case by case | not for goals other than interoperability, not for a substantially similar program (Art. 6(2)) | not for other purposes, not for a substantially similar program (s. 50B(2)(b), (3)(d)) |

The table shows that the three texts have the same *shape* (a lawful user, an interoperability purpose, a bar on copying expression). It does not show that they give the same answer to any real question, and the US column mixes a statute (§ 117, § 107) with one court's reasoning (*Sega*).

## 31.4 Contracts: licences and end-user agreements

A licence or end-user agreement is a contract, and a contract can say more than copyright does, for example "you may not reverse engineer". Two of my sources address that, and both are about the sections above, not about contracts in general. The EU directive:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'Any contractual provisions contrary to Article 6 or to the exceptions provided for in Article 5(2) and (3) shall be null and void' => Any contractual provisions contrary to Article 6 or to the exceptions provided for in Article 5(2) and (3) shall be null and void -->
> Any contractual provisions contrary to Article 6 or to the exceptions provided for in Article 5(2) and (3) shall be null and void
> (Directive 2009/24/EC, Article 8)

Note what it names: Article 6, and Article 5(2) and (3), not every exception. The sentence before it in the same Article leaves other law in place:

<!-- expect: python3 -I quote.py eu-directive-2009-24.xhtml 'The provisions of this Directive shall be without prejudice to any other legal provisions such as those concerning patent rights, trade-marks, unfair competition, trade secrets, protection of semi-conductor products or the law of contract' => The provisions of this Directive shall be without prejudice to any other legal provisions such as those concerning patent rights, trade-marks, unfair competition, trade secrets, protection of semi-conductor products or the law of contract -->
> The provisions of this Directive shall be without prejudice to any other legal provisions such as those concerning patent rights, trade-marks, unfair competition, trade secrets, protection of semi-conductor products or the law of contract
> (Directive 2009/24/EC, Article 8, first sentence)

so a contract can still matter elsewhere. The UK section says:

<!-- expect: python3 -I quote.py uk-cdpa-1988-s50B.html 'it is irrelevant whether or not there exists any term or condition in an agreement which purports to prohibit or restrict the act' => it is irrelevant whether or not there exists any term or condition in an agreement which purports to prohibit or restrict the act -->
> it is irrelevant whether or not there exists any term or condition in an agreement which purports to prohibit or restrict the act
> (CDPA 1988, s. 50B(4))

For the **United States** I read no primary source on whether a licence term that forbids reverse engineering can be enforced. **Not verified**; a contract claim is a separate question from the copyright ones above and is where a lawyer is most useful.

An open-source licence is also a contract-like text, and reading one is a skill. The licence of curl, the running case study of Book 2 (`COPYING` in the pinned tarball), is short:

<!-- listing: ../../case-study/src/curl-8.23.0/COPYING:8-10 -->
```text
Permission to use, copy, modify, and distribute this software for any purpose
with or without fee is hereby granted, provided that the above copyright
notice and this permission notice appear in all copies.
```

It grants permission, with a condition (the notice must stay). It says nothing about reverse engineering because, with the source public, there is nothing to restrict. Exercise 3 asks you to read the whole file for what it does and does not grant.

## 31.5 Technological measures

Some programs have a protection that stops you reading or running them: encryption, a licence check, a signed boot chain. United States law has a separate rule for *circumventing* such a measure, not just for copying:

<!-- expect: python3 -I quote.py us-17usc1201.htm 'No person shall circumvent a technological measure that effectively controls access to a work protected under this title' => No person shall circumvent a technological measure that effectively controls access to a work protected under this title -->
> No person shall circumvent a technological measure that effectively controls access to a work protected under this title
> (17 U.S.C. § 1201(a)(1)(A))

The same section has exceptions. Subsection (f) is the one written for this book's subject:

<!-- expect: python3 -I quote.py us-17usc1201.htm 'for the sole purpose of identifying and analyzing those elements of the program that are necessary to achieve interoperability of an independently created computer program with other programs' => for the sole purpose of identifying and analyzing those elements of the program that are necessary to achieve interoperability of an independently created computer program with other programs -->
> for the sole purpose of identifying and analyzing those elements of the program that are necessary to achieve interoperability of an independently created computer program with other programs
> (17 U.S.C. § 1201(f)(1))

It adds its own limit, in the same sentence: it applies *to the extent* the acts

<!-- expect: python3 -I quote.py us-17usc1201.htm 'to the extent any such acts of identification and analysis do not constitute infringement under this title' => to the extent any such acts of identification and analysis do not constitute infringement under this title -->
> to the extent any such acts of identification and analysis do not constitute infringement under this title
> (§ 1201(f)(1), end of the sentence)

and it defines its key word:

<!-- expect: python3 -I quote.py us-17usc1201.htm 'the term "interoperability" means the ability of computer programs to exchange information, and of such programs mutually to use the information which has been exchanged' => the term "interoperability" means the ability of computer programs to exchange information, and of such programs mutually to use the information which has been exchanged -->
> the term "interoperability" means the ability of computer programs to exchange information, and of such programs mutually to use the information which has been exchanged
> (§ 1201(f)(4))

Subsection (j), on security testing, depends on authorization:

<!-- expect: python3 -I quote.py us-17usc1201.htm 'with the authorization of the owner or operator of such computer, computer system, or computer network' => with the authorization of the owner or operator of such computer, computer system, or computer network -->
> with the authorization of the owner or operator of such computer, computer system, or computer network
> (§ 1201(j)(1))

and on staying within other law; its paragraph (2) names section 1030 of title 18, the subject of §31.6:

<!-- expect: python3 -I quote.py us-17usc1201.htm 'including section 1030 of title 18' => including section 1030 of title 18 -->
> including section 1030 of title 18
> (§ 1201(j)(2))


The statute also provides for exemptions decided by the Librarian of Congress, on a cycle:

<!-- expect: python3 -I quote.py us-17usc1201.htm 'during each succeeding 3-year period' => during each succeeding 3-year period -->
> during each succeeding 3-year period
> (§ 1201(a)(1)(C))

The 2023 volume of the Code of Federal Regulations, § 201.40, lists the exemptions then in force, and includes one for good-faith security research:

<!-- expect: python3 -I quote.py us-37cfr201.40.xml 'undertaken on a lawfully acquired device or machine on which the computer program operates' => undertaken on a lawfully acquired device or machine on which the computer program operates -->
> undertaken on a lawfully acquired device or machine on which the computer program operates
> (37 C.F.R. § 201.40(b)(16)(i), 2023 edition)

<!-- expect: python3 -I quote.py us-37cfr201.40.xml 'solely for the purpose of good-faith security research' => solely for the purpose of good-faith security research -->
> solely for the purpose of good-faith security research
> (same paragraph)

The text is careful about its own reach:

<!-- expect: python3 -I quote.py us-37cfr201.40.xml 'eligibility for that exemption is not a safe harbor from, or defense to, liability under other applicable laws' => eligibility for that exemption is not a safe harbor from, or defense to, liability under other applicable laws -->
> eligibility for that exemption is not a safe harbor from, or defense to, liability under other applicable laws
> (37 C.F.R. § 201.40(b)(16)(iii), 2023 edition)

Take that sentence seriously: an exemption from one law does not suspend the others. **Not verified:** whether the exemption is still in this form (the volume is two years old at the time of writing).

This book's samples carry no protection that restricts access, so none of its exercises touches this subsection. Chapter 26's packed programs are a different matter to think about: a packer compresses or encrypts code, and whether any given packer is a measure that "effectively controls access" is a legal question this chapter does not answer.

## 31.6 Computer-access law: authorization is the pivot

Copyright asks about copies. Computer-access law asks about *access to a computer you do not own*. In the United States the main statute is the Computer Fraud and Abuse Act. Its subsection (a)(2) is typical:

<!-- expect: python3 -I quote.py us-18usc1030.htm 'intentionally accesses a computer without authorization or exceeds authorized access, and thereby obtains' => intentionally accesses a computer without authorization or exceeds authorized access, and thereby obtains -->
> intentionally accesses a computer without authorization or exceeds authorized access, and thereby obtains
> (18 U.S.C. § 1030(a)(2))

and it defines the second phrase:

<!-- expect: python3 -I quote.py us-18usc1030.htm 'to access a computer with authorization and to use such access to obtain or alter information in the computer that the accesser is not entitled so to obtain or alter' => to access a computer with authorization and to use such access to obtain or alter information in the computer that the accesser is not entitled so to obtain or alter -->
> to access a computer with authorization and to use such access to obtain or alter information in the computer that the accesser is not entitled so to obtain or alter
> (18 U.S.C. § 1030(e)(6))

In 2021 the Supreme Court read that definition in *Van Buren v. United States*. The opinion ends by applying it to a man who had a right to use a database and used it for a purpose his employer did not approve:

<!-- expect: python3 -I quote.py van-buren-v-united-states-2021.pdf 'even though he obtained information from the database for an improper purpose' => even though he obtained information from the database for an improper purpose -->
> even though he obtained information from the database for an improper purpose
> (Van Buren, part IV)

The Court's statement of what "exceeds authorized access" means, in its own words:

<!-- expect: python3 -I quote.py van-buren-v-united-states-2021.pdf 'obtains information located in particular areas of the computer' => obtains information located in particular areas of the computer -->
> obtains information located in particular areas of the computer
> (Van Buren v. United States, 593 U.S. ___ (2021), part IV)

in the sentence that ends:

<!-- expect: python3 -I quote.py van-buren-v-united-states-2021.pdf 'that are off limits to him' => that are off limits to him -->
> that are off limits to him
> (same sentence)

So the Court's question was whether the person was allowed to obtain *that information* from the system, and its answer was not about why he wanted it. My reading is that this answers a question about the phrase "exceeds authorized access" and about a user who already had access; I did not study what the opinion says about "without authorization", and nothing I read says that probing a system you were never invited to test is permitted. For us the lesson is practical and is why this book runs everything on `127.0.0.1`, between programs we wrote: **authorization comes from the owner of the machine, in advance, and the safest form is in writing.**

On 19 May 2022 the Department of Justice announced a change in its own charging policy. The press release says:

<!-- expect: python3 -I quote.py doj-cfaa-policy-2022.html 'good-faith security research should not be charged' => good-faith security research should not be charged -->
> good-faith security research should not be charged
> (US Department of Justice press release, 19 May 2022)

Read what that is: a press release about

<!-- expect: python3 -I quote.py doj-cfaa-policy-2022.html 'revision of its policy regarding charging violations of the Computer Fraud and Abuse Act' => revision of its policy regarding charging violations of the Computer Fraud and Abuse Act -->
> revision of its policy regarding charging violations of the Computer Fraud and Abuse Act
> (same press release)

It is a statement of the Department's own charging policy: not a statute and not a court's holding. I did not read the policy itself, so what it covers, and whether it still applies, are **not verified**.

## 31.7 Security research and disclosure

Suppose an investigation finds a flaw in someone else's product. The sources below are practices and policies, not statutes, but they are the shared understanding of how to do it well. The CERT Coordination Center's guide defines the term:

<!-- not machine-checked: fetched from certcc.github.io/CERT-Guide-to-CVD on 2026-11-17 and not stored in the repository -->
> Coordinated Vulnerability Disclosure (CVD) is the process of gathering information from vulnerability finders, coordinating the sharing of that information between relevant stakeholders, and disclosing the existence of software vulnerabilities and their mitigations to various stakeholders including the public.
> (CERT Guide to Coordinated Vulnerability Disclosure, "What is The CERT Guide to CVD about?")

and Google's Project Zero publishes a concrete policy with a deadline:

<!-- not machine-checked: fetched from googleprojectzero.blogspot.com on 2026-11-17 and not stored in the repository -->
> Project Zero follows a "Full X" disclosure policy, which means that a vendor has X days after Project Zero notifies them of a vulnerability to make a patch available to users. After X days, Project Zero will publicly disclose details of the vulnerability, regardless of when the vulnerability is fixed. X is currently 90.
> (Project Zero, Vulnerability Disclosure Policy, as fetched on 2026-11-17; the same page says it plans to move to 60 days on 2 February 2027 and to 30 days on 3 January 2028)

Those two show a *range*: a process that coordinates among stakeholders, and a policy with a clock. Neither is *the* rule. The international standards (ISO/IEC 29147 for disclosure, 30111 for handling) exist; I did not read them.

```text
   day 0           day 0-1            day ~7                 fix or deadline
     |---------------|------------------|-----------------------------|----> agreed public
     found, on your  private report     acknowledged? if not,         description (class of
     own authorized  to owner or        try again and involve a       flaw, mitigation);
     system          coordinator        coordinator; no publication   credit as agreed
                                        yet
   Project Zero's clock today is 90 days; yours is a decision, written down in the report.
```

What the practice has in common, and what the template `disclosure-template.md` in this chapter's directory asks for:

1. **Report to the owner or a coordinator**, privately, with enough to reproduce the problem and no more. Say what you tested, on what, with what authorization.
2. **Say what you did not do.** No data kept beyond what the report needs; no access beyond what the test required; no use of the finding.
3. **Give a timeline**, and agree it. A silent vendor is a reason to escalate to a coordinator, not a reason to publish at once.
4. **Publish carefully.** A write-up that explains the class of flaw helps defenders; working exploit code for an unpatched product helps attackers. Which side you land on is a decision you own.
5. **Keep records**: what you tested, when, with whose permission, what you sent and what came back.

## 31.8 Jurisdictions: what changes when the border does

The three jurisdictions I read are enough to show the point. The texts agree on a few concepts (a lawful user, an interoperability purpose, no copying of expression) and differ in the conditions, the vocabulary (*fair use*, *decompilation*, *technological measure*) and the remedy. Between the US and EU texts above, for example, the EU text lists three conditions of decompilation in Article 6(1) and two limits in Article 6(2), while the US interoperability exception in § 1201(f) is a rule about *circumvention*, tied by its last clause to infringement. Neither contains the other.

For a project that crosses borders (a vendor in one country, a researcher in another, a server in a third) the practical rule is: **ask the question of each place**. Which of them applies to you is a legal question, and the right adviser is a lawyer who knows the places, not a chapter.

## 31.9 Ethics asks more than law does

A text can allow what a decent person would not do. Questions I ask myself, for which I have no citations because they are not law:

- **Whose data is in the thing I am studying?** A capture of a protocol, a crash dump, a database file or a firmware image may hold other people's messages, credentials or health data. Look at it as little as the investigation needs, keep it as short a time as you can, and do not publish it.
- **What can go wrong in the world if I am right?** A flaw in a medical device or an industrial controller is not a flaw in a game. Disclosure timelines that suit a web service may not suit a pacemaker.
- **Am I testing my own thing?** Everything in this book runs on the reader's machine, on programs we wrote, on `127.0.0.1`. That is deliberate and it is the form of the rule that needs no lawyer.
- **Am I honest in my report?** Say what you ran, what you could not test, what surprised you. Chapter 30's implementation record says plainly that one author did every role, and that is the model.
- **Credit and consent.** Credit the people whose work you built on; ask the owner before you publish about their product.

## 31.10 What a clean room does and does not do

Chapters 27 to 30 teach a *procedure*: observe, write a specification, implement from it, record every step. Its value is evidence: a record of the steps lets you show how the replacement came to be what it is. It is a good practice, and it has limits:

- It does not decide whether the *observation* was allowed: that is §31.3 to §31.6, and the clean-room record says nothing about it unless you wrote the answer in.
- It does not guarantee legal compliance, which is the point this part of the book makes in its outline. The EU text's limit on a program "substantially similar in its expression" (Article 6(2)(c) above) is about the result, whatever the route.
- It is only as good as the people who follow it. A record that claims a separation that did not happen is worse than none.

So the clean-room folder you keep for Part VI's projects needs a first page that this chapter is the reason for: the scope, the authorization, the questions of §31.2 with their answers, the date and the name of the lawyer you asked, if you asked one.

## 31.11 When to stop and ask a lawyer

Stop and get qualified advice, from a person licensed where the facts are, if any of these is true:

- You are about to *circumvent* a protection (encryption, a signature, a licence check) rather than study it.
- The machine, the account or the data is not yours and you do not have written permission to test it.
- You intend to *publish* something that comes from the product (code, a key, a captured dataset, an exploit), or to *sell* or *distribute* a replacement.
- Your employer, a customer or a contract may claim the work or forbid it (non-disclosure, a licence, an employment agreement).
- You are in, or the vendor or server is in, a country whose law you have not read.
- You have been sent a letter. Do not reply before you have advice.

## 31.12 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch31/`, re-derived by `check_ch31.py`. The solutions are **reasoning**, never a verdict: each says which question or text bears on the case and what you would need to know, and says when to ask a lawyer.

1. **Read the directive.** From the cached Directive 2009/24/EC, list the three conditions of Article 6(1)(a) to (c) and the three limits of Article 6(2)(a) to (c). For an investigation of a purchased device whose file format you want to read, say which of the six you could satisfy from what you know, and what you would have to find out.
2. **Six scenarios.** For each, say which of the five questions of §31.2 has no answer yet, which sections of this chapter bear on it, and whether you would stop and ask a lawyer: (A) you disassemble a program you bought to write a compatible reader for its file format; (B) you port-scan a stranger's server because you are curious; (C) you analyse a malware sample from a public feed inside an isolated machine; (D) you extract the key from a device you own to run your own firmware on it; (E) you publish a patch that disables a licence check; (F) you find a flaw in an open-source library.
3. **Read a licence.** Read curl's `COPYING` (`../../case-study/src/curl-8.23.0/COPYING`). What does it permit, under what condition, what does it disclaim, and what does it say about advertising? Is there anything in it about reverse engineering?
4. **A disclosure report.** A fictional "AcmeNode" firmware accepts an unauthenticated `reboot` message (facts in the solution file's header). Fill in `disclosure-template.md` from the facts, with the timeline, the scope and the things you did not do. Do not write exploit code.
5. **The record's claims.** Read Chapter 30's `records/tabfmt-v2.md`. Which of its statements would a reviewer accept as evidence, and which are procedure only? What would you add before calling it a clean-room record?
6. **One sentence, three jurisdictions.** The US, EU and UK texts above each limit what you may do with what you learn. Find, with `quote.py`, the sentence in each that bars using the information to write a program substantially similar in expression, and the one that limits the information to the interoperability purpose.

## 31.13 Independent challenge: a scoping memo

You have bought a small network-attached device. You want to read its undocumented backup file format so that a program you write can restore the backups. Write a **scoping memo** using `scoping-memo-template.md`: what you want and why; what you have (a lawful copy? where from? the licence terms you read); what you will do and will not do; the sources of information you will use; the records you will keep (§30.12's style); the answers to the five questions; the questions for a lawyer; and your stop conditions. The memo does not say the project is lawful: it says what you will do before you start, so that a lawyer, a reviewer or you in a year can see it.

## 31.14 Documentation exercise

Read 17 U.S.C. § 1201(f) in `reference/manuals/legal/us-17usc1201.htm` (the file is HTML; `quote.py` strips the tags). Find: the three things paragraph (1) says a person may do, the one thing paragraph (2) says about *tools*, and the condition paragraph (3) puts on sharing what was learned. Then find in 37 C.F.R. § 201.40(b)(16) the definition of "good-faith security research" and the paragraph that says what the exemption is not. Verify each quotation you make with `quote.py`.

## 31.15 Investigation report (template)

For the *legal and ethical* part of any investigation: **the scope and the authorization (who allowed what, in writing); what you had and where it came from; the licence and any contract you read, with the sentences that mattered; any protection you met and what you did about it; the data you touched and how you handled it; the questions you could not answer and whom you asked; the disclosure (to whom, when, what they said); the records you kept.** §31.13 is the model.

## 31.16 Summary

- Law, contract, policy and ethics are different layers. A yes from one is not a yes from the others, and an exemption from one law (§ 1201, say) does not suspend another (§ 1030); the exemption's own text says so.
- Texts differ by country and the same words (*lawful user*, *interoperability*, *authorization*) do different work. Read the text of the place; this chapter read three.
- Authorization comes from the owner and is best in writing. *Van Buren* narrowed one phrase of one statute; it did not make unauthorised probing safe.
- A clean room is evidence of a procedure. It neither establishes that the observation was allowed nor that the product is lawful.
- Disclosure has norms (a private report, a timeline, a careful write-up) and several policies (a clock of 90 days at one place today). Neither is law.
- When a stop condition of §31.11 is met, stop and ask a lawyer.

## 31.17 What to carry forward

- The projects of Part VII each begin with a scoping memo (§31.13): the clean-room project (Project 5) also keeps the provenance record of Chapter 30.
- The templates `disclosure-template.md` and `scoping-memo-template.md` are in this chapter's directory; the report templates of the appendices cover the technical side.
- The cached primary texts live in `reference/manuals/legal/`, with their licence status in `reference/manuals/MANIFEST.md`. Read the originals for anything that matters: a copy is a snapshot.
