# words-data-oewn

Open English WordNet 2025, unpacked, for the [words](https://github.com/roja/words) gem. Installing it
beside `words` means no download and no zip reader: `words` finds an installed data gem by name and
reads the edition it carries.

```sh
gem install words words-data-oewn
```

Its version follows the edition it carries rather than the library's: `2025.1.0` is the 2025 edition,
first build. The library it is read by is the one it names, `words ~> 1.0`.

The edition is not in this repository. `ruby words-data-oewn/build` fetches the release, refuses it
unless its SHA-256 is the one the build records, unpacks it, and writes the sense tag counts Princeton
WordNet 3.0 holds for these senses, carried across by sense key. Then build the gem from its own
directory:

```sh
cd words-data-oewn && gem build words-data-oewn.gemspec
```

## Licences

Open English WordNet 2025 is licensed CC BY 4.0; its attribution is in `NOTICE.txt` beside the data,
and a built gem's notice also says how far the counts reach, from the build that carried them. The
tag counts come from Princeton WordNet 3.0, whose licence travels with them in `LICENSE-princeton`.
The edition's own `index.sense` writes a count of zero for every sense, because it ships no
`cntlist`; a sense the carried counts do not reach answers none, never zero, which is what a word's
frequency is on the Princeton edition too where it holds no count. How many senses carry one is
written into `NOTICE.txt` when the gem is built, and `words-data-oewn/build` prints it.
