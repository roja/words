# Where the dictionary comes from

`words` ships no WordNet data. It reads a dictionary that is already on the machine, and it can fetch
one. This page says which editions it reads, where each comes from, and what its licence asks of you.

## The editions

| edition | `WORDS_EDITION` | source |
|---|---|---|
| Princeton WordNet 3.0 | `princeton-3.0` | fetched by `words data install`, from `wordnetcode.princeton.edu` |
| Princeton WordNet 3.1 | `princeton-3.1` | read where it lies: a copy of your own, named when you open it |
| Open English WordNet 2025 | `oewn-2025` | a release you unpack yourself, or `words-data-oewn` 2025.1.0 |
| Open English WordNet 2026 | `oewn-2026` | the `words-data-oewn` gem, or a release you unpack yourself |

The edition is recognised from the notice WordNet prints at the head of its data files, and a
dictionary whose notice names no edition this version reads is refused rather than guessed at. The
2023 and 2024 Open English WordNet releases are refused because their notices cannot be told from
2025's, which prints the same year. A
pinned edition that is not installed raises an error naming how to install it. A synset id names a
byte offset in one edition's data file, so the same id in another edition answers with another word,
or none.

## What a lookup reads, in order

1. the edition a program pins, with `WORDS_EDITION` or `Words::Wordnet.new(edition: ...)`;
2. the dictionary your last `words data install` chose, which is a choice and is not taken away by
   installing anything else;
3. the edition a data gem carries, newest installed version first;
4. a dictionary the system installed.

`words edition` prints the edition and the directory a lookup will read, before it reads anything.

## Princeton WordNet

`words data install` fetches Princeton WordNet 3.0 and unpacks it into your data directory with the
licence notice it travels under, `LICENSE` and `NOTICE.txt` beside the data. It was made at Princeton
University's Cognitive Science Laboratory and is distributed under the WordNet licence, Copyright
2006 by Princeton University, reproduced verbatim in that file.

The archive is verified against the SHA-256 this version records before anything is unpacked, so a
copy that went wrong on the way down is refused rather than installed.

## Open English WordNet

Open English WordNet derives from Princeton WordNet under the WordNet licence, and its team develops
it further under the [Creative Commons Attribution 4.0 International
licence](https://creativecommons.org/licenses/by/4.0/). Credit both.

The `words-data-oewn` gem carries the 2026 edition already unpacked, so a machine that installs it
needs no download and no zip reader: `gem install words-data-oewn` beside `gem install words` is the
whole of that installation. The gem reads those files and redistributes none. Its version moves with
the edition it carries, so a machine may keep an older version installed beside a newer one: a pin
chooses among the installed data gems, and `oewn-2025` reads the 2025.1.0 gem where that one is
installed. Without a pin the newest installed version is read.

## The evocation data

`words data install evocation` fetches Princeton's evocation release, 100,000 judgements by human
raters about how close one sense is to another, and `Words::Synset#evocations` answers them.
Nothing of it ships in the gem, and nothing is installed unless that command is run: a lookup never
needs it.

It is fetched rather than redistributed because the release carries a usage statement and no licence.
The statement, from its own `README.TXT`, asks that you "don't pass it off as your own" and that if
you publish something that uses these data you cite: Jordan Boyd-Graber, Christiane Fellbaum, Daniel
Osherson and Robert Schapire, "Adding Dense, Weighted Connections to WordNet". That file travels
verbatim beside the data, and `NOTICE.txt` records the archive it came from and its SHA-256.

The archive is verified against the SHA-256 this version records before anything is unpacked, and an
archive that is not the one expected is refused rather than guessed at.

## Environment

- `WORDS_DATA_DIR` names the directory dictionaries are fetched into, `~/.local/share/words` by
  default, or `%LOCALAPPDATA%\words` on Windows. An empty value keeps no dictionary of the gem's own.
- `WORDS_CACHE_DIR` names the directory a dictionary's lookup index is cached in, `~/.cache/words` by
  default. An empty value keeps no copy, and the index is read afresh each time.
- `WORDS_EDITION` pins the edition a lookup reads: `princeton-3.0`, `princeton-3.1`, `oewn-2025` or
  `oewn-2026`, and the short name `oewn` names 2026. `Words::Wordnet.new(edition: ...)` pins one object.
