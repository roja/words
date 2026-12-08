<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-dark.svg">
    <img src="docs/assets/logo.svg" alt="words" width="360">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/roja/words/actions/workflows/ci.yml"><img src="https://github.com/roja/words/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-blue" alt="Licence: MIT"></a>
  <a href="https://rubygems.org/gems/words"><img src="https://img.shields.io/gem/v/words" alt="gem version"></a>
</p>

`words` is a Ruby library for WordNet, the English lexical database. Give it a word and it answers with
that word's senses, their definitions and examples, and the relations between senses, such as synonyms,
hypernyms and antonyms. It reads the dictionary's own files in plain Ruby, with no compiled extension
and no runtime dependency, and it fetches a dictionary of its own, so a `gem install words` answers on a
machine with nothing else installed.

It was first written in 2009 and first published in 2010, over fifteen years ago, and this release
brings it up to date. It reads the editions in use today, answers an inflected word with the base form
it comes from, and keeps the calls existing programs make.

## Status

Usable. Version 1.0 reads Princeton WordNet 3.0 and 3.1 and Open English WordNet 2025.

<!-- claims:start -->
- **correctness coverage**: 229 of 229 terms answered as the Natural Language Toolkit's WordNet reader (NLTK 3.10.4) answers them, on Princeton WordNet 3.0 and on Open English WordNet 2025. The comparison covers the senses of each term and, for each sense, its lemmas, definition, examples, sense key and relations.
- **lookup latency**: opening a dictionary costs 0.19 to 0.24 seconds the first time in a process and tens of milliseconds after it, and two opens add about 2 to 3 MB. A word the dictionary has already answered comes back in under 0.01 ms, and one it has not in 0.6 to 1.7 ms. The sense index is built once per dictionary in about a second, and every process after that reads it in under 10 ms at 44 to 54 MB, where it used to hold 152.
- **works anywhere**: installed from the built gem and quick started in CI on Linux, macOS and Windows, with nothing else installed.
<!-- claims:end -->

- works today: the calls existing users make, Princeton WordNet 3.0 and 3.1, Open English WordNet, morphology, sense keys and word frequencies.
- not yet: similarity scores, and wordnets in languages other than English. The design leaves room for both.

A program written against version 0.4.x goes on running. `Words::Wordnet.new(:tokyo)` is answered by the
pure backend without a word of warning, since it answers the same senses, and `bin/build_wordnet` now
fetches a dictionary where it once built one. A call whose answer has to differ says so once on standard
error, and the changelog's [Upgrading from 0.4](CHANGELOG.md#upgrading-from-04) names each one.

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

Senses' evocations, the human judgements about how close two senses are, are a fetch of their own,
because Princeton's release carries a usage statement rather than a licence and none of it ships in
the gem. Without it `Synset#evocations` answers `nil`; a lookup never needs it.

```sh
words data install evocation
```

## Usage

- The senses of a word, by part of speech. `Words::Wordnet#find` answers a `Words::Homographs` naming
  the parts of speech the word is used in, and the senses in each.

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

- A synset by its id, without a lookup first, and the relations it holds. This is danielrekshan's
  `synset` method, from his 2012 fork, and an id is the edition's own.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; b = w.find("bat").nouns.first; puts w.synset(b.synset_id).sense_keys.inspect, b.relations(:hypernym).first.destination.words.join(", ")'
```

```text
["bat%1:05:00::", "chiropteran%1:05:00::"]
placental, placental mammal, eutherian, eutherian mammal
```

- An inflected word, answered with the word it comes from in every part of speech it can be read in. It
  reads the binary's exception lists and WordNet's own rules for regular endings, so `runners-up` finds
  `runner-up` while `attorneys general` finds nothing.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; puts w.lemmatize("mice"); puts w.lemmatize("was"); puts w.find("geese").lemma'
```

```text
mouse
be
goose
```

- How often a word was tagged in the semantic concordance, the frequency asked for in 2011. The count is
  the word's own senses, not the words that share its synsets, and `nil` where no count is recorded.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.find("mouse").frequency'
```

```text
14
```

Point the gem at a dictionary of your own and it reads it where it lies, recognising the edition from the
notice at the head of its files. `Words::Wordnet.new(:pure, "/usr/share/wordnet")` opens one, and
`#wordnet_connection.edition` reports what it read. More examples are in [examples.rb](examples.rb).

## Working on it

```sh
bundle install
bundle exec rspec --tag ~slow
bundle exec rubocop
```

The fast tier needs no dictionary, because a small fixture is committed at the offsets its synsets name.
The slow tier reads a real dictionary you name:

```sh
WORDS_WORDNET=/path/to/WordNet-3.0/dict bundle exec rspec --tag slow
```

Name the second as well, `WORDS_OEWN=/path/to/oewn2025`, and both editions are read in one run, which is
how they are compared. A change to what the gem answers is measured on both.

## Licence

MIT, see [LICENSE](LICENSE). The gem ships no dictionary, since `words data install` fetches one with the
licence notice it travels under. [Where the data comes from, and what its licences say](docs/data.md).
