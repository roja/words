# words

![words](docs/assets/logo.svg)

`words` is a Ruby library for WordNet, the English lexical database: give it a word and it answers with that word's senses, their definitions and examples, and the relations between senses, such as synonyms, hypernyms and antonyms. It reads the dictionary files WordNet itself ships, in plain Ruby, with no compiled extension and no runtime dependency.

`words` was first written in 2010, over fifteen years ago. This release brings that library up to date. It reads the WordNet editions in use today and never answers `nil` for a word a dictionary holds. It fetches its own dictionary, so nothing has to be installed first, and answers an inflected word with its base form. A program written in 2010 finds its calls still working, or told once where one has changed.

## Status

Usable. Version 1.0 reads Princeton WordNet 3.0 and 3.1 and Open English WordNet, and keeps the calls its users make.

<!-- claims:start -->
- **correctness coverage**: 37 of 37 terms answered as the Natural Language Toolkit's WordNet reader (NLTK 3.10.4) answers them, on Princeton WordNet 3.0 and on Open English WordNet 2025. The comparison covers the senses of each term and, for each sense, its lemmas, definition, examples, sense key and relations, and runs in the slow tier as `spec/agreement_spec.rb`.
- **lookup latency**: on one core of a shared machine, on both editions: opening a dictionary costs 0.19 to 0.24 seconds the first time in a process and tens of milliseconds after it, and two opens add about 2 to 3 MB. A word the dictionary has already answered comes back in under 0.01 ms, and one it has not in 0.6 to 1.7 ms. The sense index is built once for each dictionary, in about a second, and every process after that reads it in under 10 ms, at 44 to 54 MB where it used to hold 152. A slow-tier example fails if an open or a repeated lookup goes past a margin of these.
- **compatibility**: the calls version 0.4.6 documented answer as they did, or answer with a warning, given once, that says what to use instead. A spec runs each of them against this version.
- **works anywhere**: installed from the built gem and quick started in CI on Linux, macOS and Windows, with nothing else installed.
<!-- claims:end -->

- works today: the calls existing users make, Princeton WordNet 3.0 and 3.1, Open English WordNet, morphology, sense keys and word frequencies.
- not yet: similarity scores, and wordnets in languages other than English. The design leaves room for both.

## Compatibility

A program written against version 0.4.x goes on running: a call that answers differently says so once, on standard error. The changelog's [Upgrading from 0.4](CHANGELOG.md#upgrading-from-04) names every break and what to do, and a spec runs every call it documented.

## Quick start

Install the gem with `gem install words`, then fetch a dictionary once.

```sh
words data install
```

Then look a word up.

```sh
ruby -rwords -e 'bat = Words::Wordnet.new.find("bat"); puts bat.to_s; puts bat.nouns.first.words.join(", ")'
```

```text
bat, noun/verb
bat, chiropteran
```

## Usage

- The senses of a word, by part of speech. `Words::Wordnet#find` answers a `Words::Homographs`: which parts of speech the word is used in, and how many senses it has in each.

```sh
ruby -rwords -e 'run = Words::Wordnet.new.find("run"); puts run.available_pos.inspect; puts run.verb_count'
```

```text
[:noun, :verb]
41
```

- The definition and examples of a sense, with the lexical file it belongs to.

```sh
ruby -rwords -e 'quickly = Words::Wordnet.new.find("quickly").adverbs.first; puts quickly.lexical_category; puts quickly.definition; puts quickly.examples.inspect'
```

```text
adv_all
with rapid movements
["he works quickly"]
```

- A synset by its id, without a lookup first, and the relations it holds. This is danielrekshan's `synset` method, from his 2012 fork. An id is the edition's own:

```sh
ruby -rwords -e 'w = Words::Wordnet.new; b = w.find("bat").nouns.first; puts w.synset(b.synset_id).sense_keys.inspect, b.relations(:hypernym).first.destination.words.join(", ")'
```

```text
["bat%1:05:00::", "chiropteran%1:05:00::"]
placental, placental mammal, eutherian, eutherian mammal
```

- An inflected word, answered with the word it comes from, in every part of speech it can be read
  in. It reads the binary's exception lists and WordNet's own rules for regular endings, so
  `runners-up` finds `runner-up` while `attorneys general` finds nothing.

```sh
ruby -rwords -e 'words = Words::Wordnet.new; puts words.lemmatize("mice"); puts words.lemmatize("was"); puts words.find("geese").lemma'
```

```text
mouse
be
goose
```

- How often a word was tagged in the semantic concordance, the frequency asked for in 2011: the word's own senses, not the words that share its synsets, and `nil` where no count is recorded, as does Open English WordNet's archive.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.find("mouse").frequency'
```

```text
14
```

Point the gem at a dictionary of your own and it reads it where it lies. It recognises the edition from the notice WordNet prints at the head of its files.

```ruby
data = Words::Wordnet.new(:pure, "/usr/share/wordnet")  # or /usr/local/WordNet-3.0/dict
data.wordnet_connection.edition                          # => :princeton_30
```

More examples are in [examples.rb](examples.rb); the API is documented in the source.

## Data, licences and attribution

The gem ships no WordNet data. `words data install` fetches Princeton WordNet 3.0 into your data directory and unpacks it with the licence notice it travels under, in `LICENSE` and `NOTICE.txt` beside the data. It was made at Princeton University's Cognitive Science Laboratory and is distributed under the WordNet licence, Copyright 2006 by Princeton University, reproduced verbatim in that file.

Open English WordNet is read too. That edition derives from Princeton WordNet under the WordNet licence, and its team develops it further under the Creative Commons Attribution 4.0 International licence. Credit both. The gem reads those files and redistributes none.

A second gem, `words-data-oewn`, carries Open English WordNet 2025 already unpacked, so a machine that installs it needs no download. A lookup reads, in this order: the edition you pinned; the dictionary your last `words data install` chose; a data gem's edition; then one the system installed. `words edition` prints the edition and directory a lookup will read, and a pinned edition that is not installed is an error, not a fallback: a synset id names a byte offset in one edition's file and answers with another synset, or none, in another's. Its tag counts are Princeton's, carried across by sense key.

- `WORDS_DATA_DIR` names the directory dictionaries are fetched into, `~/.local/share/words` by default or `%LOCALAPPDATA%\words` on Windows. An empty value keeps no dictionary of the gem's own.
- `WORDS_CACHE_DIR` names the directory a dictionary's lookup index is cached in, `~/.cache/words` by default. An empty value keeps no copy, and the index is read afresh each time.
- `WORDS_EDITION` pins the edition read: `princeton-3.0`, `princeton-3.1` or `oewn-2025`. `Words::Wordnet.new(edition: ...)` pins one object.

## Working on it

```sh
bundle install
bundle exec rspec --tag ~slow
bundle exec rubocop
```

The fast tier needs no dictionary: a small fixture is committed, at the offsets its synsets name. The slow tier reads a real dictionary you name:

```sh
WORDS_WORDNET=/path/to/WordNet-3.0/dict bundle exec rspec --tag slow
```

Name the second as well and both editions are read in one run, which is how they are compared: `WORDS_OEWN=/path/to/oewn2025`. A change to what the gem answers is measured on both.

## Licence

MIT, see [LICENSE](LICENSE). WordNet's own licence covers the dictionary data, which the gem does not ship.
