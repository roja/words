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

words is a Ruby library for WordNet, the English dictionary that knows how words relate to each other.
Give it a word and it tells you its senses, what each one means, examples of it in use, and how the
senses connect: synonyms, broader and narrower terms, opposites and so on.

## Status

Usable. It's plain Ruby with no dependencies, and it fetches its own dictionary, so `gem install words`
plus one command is all it takes. Version 1.0 reads Princeton WordNet 3.0 and 3.1 and Open English
WordNet 2025 and 2026, and the `words-data-oewn` gem carries 2026.

<!-- claims:start -->
- **the same answers as WordNet's own tools, on every edition it reads**: It gives the same answers as NLTK's WordNet reader, the usual Python one, on every term we check but one, on Princeton WordNet 3.0, Open English WordNet 2025 and Open English WordNet 2026.
- **quick enough for interactive use, and the first open paid once**: Quick: a word comes back in about a millisecond, and opening a dictionary takes a fraction of a second.
- **no system packages needed: the gem fetches its own dictionary**: Installs and runs on Linux, macOS and Windows with nothing else installed.
<!-- claims:end -->

Not there yet: wordnets in other languages. There's room in the design for it.

A program written against 0.4 goes on working: the calls whose answer is the same are answered
silently, and the ones whose answer changed say so once on standard error. [Upgrading from
0.4](CHANGELOG.md#upgrading-from-04) lists each change, and the measurements behind it all are in
[docs/evidence.md](docs/evidence.md).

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

Evocations (people's judgements of how closely two senses are related) are a separate download, because
Princeton publishes them with a usage statement rather than a licence: `words data install evocation`.
[Where the data comes from, and what its licences say](docs/data.md) has the detail.

## Usage

- Every sense of a word, by part of speech, and what a sense means with examples.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; run = w.find("run"); puts run.available_pos.inspect, run.verb_count; quickly = w.find("quickly").adverbs.first; puts quickly.lexical_category, quickly.definition, quickly.examples.inspect'
```

```text
[:noun, :verb]
41
adv_all
with rapid movements
["he works quickly"]
```

- An inflected word, answered with the word it comes from: `runners-up` finds `runner-up`, while
  `attorneys general` sensibly finds nothing.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; puts w.lemmatize("mice"); puts w.lemmatize("was"); puts w.find("geese").lemma'
```

```text
mouse
be
goose
```

- A sense by its sense key, the name the tagged corpora keep: it goes on naming the same sense from one
  edition to the next, where a synset id names a byte offset in one edition's file. A key the dictionary
  doesn't hold answers `nil`.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; s = w.sense("mouse%1:05:00::"); puts s.synset_id, s.lemma'
```

```text
n02330245
mouse
```

- The whole dictionary without knowing the words first: every sense of a part of speech, read from its
  data file, or every lemma of its index. With no part of speech, the four are walked in turn.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.each_synset(:verb).count'
```

```text
13767
```

You can also point it at a dictionary you already have, and it works out which edition it is:
`Words::Wordnet.new(:pure, "/usr/share/wordnet")`. [More examples](docs/usage.md) covers similarity,
sentence frames, frequencies and climbing a sense's tree, and [examples.rb](examples.rb) has more
still.

## Working on it

```sh
bundle install
bundle exec rspec --tag ~slow --tag ~nightly    # the fast tier: seconds, and no dictionary
bundle exec rubocop
```

The suite runs in three tiers, chosen by tag. The fast one is what an edit goes through and needs no
dictionary, since a small one is committed; the other two read a real one, which CI installs for them.
A spec that takes more than five seconds is made fast or tagged `slow`, so the fast tier keeps its wall.

| Tier | Command | What it needs |
|---|---|---|
| fast | `bundle exec rake spec` | nothing |
| slow | `bundle exec rake spec:slow` | `WORDS_WORDNET=/path/to/WordNet-3.0/dict` |
| nightly | `bundle exec rake spec:nightly` | a whole dictionary, and a schedule rather than a change |

`bundle exec rake spec:all` runs every tier. `WORDS_OEWN` and `WORDS_OEWN_2026` name Open English
WordNet copies to read beside the Princeton one, and `WORDS_DATAGEM` the data gem's own directory.

## Licence

MIT, see [LICENSE](LICENSE). The gem doesn't ship a dictionary: `words data install` fetches one along
with its own licence notice, and [Where the data comes from, and what its licences
say](docs/data.md) has the detail.
