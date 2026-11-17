# tally documentation

`tally` counts lines, words and bytes. This directory is the whole documentation set; each document has one job.

| Document | For whom | Question it answers |
|---|---|---|
| [User guide](user-guide.md) | people who call the library or run the tool | How do I use it? |
| [Configuration](config.md) | people who run the tool | What can I put in a config file? |
| [Architecture](architecture.md) | people who change it | How is it built and why? |
| [Decision records](adr/README.md) | people who want to change an old decision | Why did we choose this? |
| [Compatibility policy](compat.md) | people who depend on it | What may change in the next release? |
| [Maintenance](maintenance.md) | whoever releases it | How do we keep it healthy? |
| [Changelog](../CHANGELOG.md) | everyone | What changed in each release? |
| man pages `man/tally.1`, `man/tally.conf.5` | people at a terminal | The same facts, where `man` finds them |

The generated reference of the public declarations comes from the doc comments: `zig build docs` writes it to `zig-out/docs`.
