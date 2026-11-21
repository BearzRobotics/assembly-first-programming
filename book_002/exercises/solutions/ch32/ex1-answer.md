# Chapter 32, exercise 1: read the directive

Source: `reference/manuals/legal/eu-directive-2009-24.xhtml` (Directive 2009/24/EC, Article 6). This is reasoning about how to read a text, not a conclusion about any real case.

| | text | what you would need to know |
|---|---|---|
| 6(1)(a) | those acts are performed by the licensee or by another person having a right to use a copy of a program, or on their behalf by a person authorised to do so | Do I have a right to use my copy (what does the licence say; did I buy it)? Is someone doing this for me authorised? |
| 6(1)(b) | the information necessary to achieve interoperability has not previously been readily available to the persons referred to in point (a) | Did I look for the vendor's documentation, a published specification, a standard? If it exists, this condition is not met. |
| 6(1)(c) | those acts are confined to the parts of the original program which are necessary in order to achieve interoperability | Can I limit my analysis to the code that reads and writes the file, and keep a record that I did? |
| 6(2)(a) | to be used for goals other than to achieve the interoperability of the independently created computer program | Is everything I learn used only for the reader/writer of the format? |
| 6(2)(b) | to be given to others, except when necessary for the interoperability of the independently created computer program | Will I publish or share the analysis, and is each recipient someone who needs it for that purpose? |
| 6(2)(c) | to be used for the development, production or marketing of a computer program substantially similar in its expression, or for any other act which infringes copyright | Does my program copy the vendor's expression (structure, naming, code), or only the file format's behaviour? |

For a purchased device whose backup format you want to read, I could say from what I know: (a) probably yes if the licence allows use of my copy, but I must read it; (b) only after searching for documentation; (c) and (6)(2) are things I control by how I work: a written scope, a specification of behaviour and an implementation from it (Chapters 28 to 31). Whether this satisfies the national law of any country is **not verified**, and is a question for a lawyer.

```quotes
eu-directive-2009-24.xhtml | those acts are performed by the licensee or by another person having a right to use a copy of a program, or on their behalf by a person authorised to do so
eu-directive-2009-24.xhtml | the information necessary to achieve interoperability has not previously been readily available to the persons referred to in point (a)
eu-directive-2009-24.xhtml | those acts are confined to the parts of the original program which are necessary in order to achieve interoperability
eu-directive-2009-24.xhtml | to be used for goals other than to achieve the interoperability of the independently created computer program
eu-directive-2009-24.xhtml | to be given to others, except when necessary for the interoperability of the independently created computer program
eu-directive-2009-24.xhtml | to be used for the development, production or marketing of a computer program substantially similar in its expression, or for any other act which infringes copyright
```
