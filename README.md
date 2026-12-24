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
senses connect: synonyms, broader and narrower terms, opposites and so on. It's plain Ruby with no
dependencies, and it fetches its own dictionary, so `gem install words` plus one command is all it
takes.

I wrote it in 2010 for my research at Bristol, which was about getting a robot to act on a plain English
command. Language is ambiguous in ways people barely notice, so the robot needed to look up every sense
a word could have, and WordNet was the best dictionary for that. People kept using it long after I'd
moved on, so this release brings it up to date: it reads the dictionaries in use today, understands
"mice" as "mouse", and keeps working for programs written against the old version.

## Status

Usable. Version 1.0 reads Princeton WordNet 3.0 and 3.1 and Open English WordNet 2025 and 2026, and the
`words-data-oewn` gem carries 2026.

<!-- claims:start -->
- **the same answers as WordNet's own tools, on every edition it reads**: It gives the same answers as NLTK's WordNet reader, the usual Python one, on every term we check, in both editions.
- **quick enough for interactive use, and the first open paid once**: Quick: a word comes back in about a millisecond, and opening a dictionary takes a fraction of a second.
- **no system packages needed: the gem fetches its own dictionary**: Installs and runs on Linux, macOS and Windows with nothing else installed.
<!-- claims:end -->

Not there yet: wordnets in other languages. There's room in the design for it.

If you have a program written against 0.4, it should carry on working. Some of the calls are
answered silently because the answer is the same: `Words::Wordnet.new(:tokyo)` reads the dictionary
through the pure backend that answers in its place, and `bin/build_wordnet` accepts its `--quiet`
and dataset flags without a word, printing its one line saying what it did. Where an answer has had
to change, the call says so once on standard error, and [Upgrading from
0.4](CHANGELOG.md#upgrading-from-04) lists each one. The measurements behind all of this are in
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
Princeton publishes them with a usage statement rather than a licence, so I can't ship them in the gem.
Without them `Synset#evocations` answers `nil`, and nothing else needs them.

```sh
words data install evocation
```

## Usage

- Every sense of a word, by part of speech.

```sh
ruby -rwords -e 'run = Words::Wordnet.new.find("run"); puts run.available_pos.inspect; puts run.verb_count'
```

```text
[:noun, :verb]
41
```

- What a sense means, with examples.

```sh
ruby -rwords -e 'quickly = Words::Wordnet.new.find("quickly").adverbs.first; puts quickly.lexical_category; puts quickly.definition; puts quickly.examples.inspect'
```

```text
adv_all
with rapid movements
["he works quickly"]
```

- A synset by its id, and the senses it's related to. This is danielrekshan's `synset` method, from his
  2012 fork, credit where it's due.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; b = w.find("bat").nouns.first; puts w.synset(b.synset_id).sense_keys.inspect, b.relations(:hypernym).first.destination.words.join(", ")'
```

```text
["bat%1:05:00::", "chiropteran%1:05:00::"]
placental, placental mammal, eutherian, eutherian mammal
```

- How a sense climbs to the root of its tree: each path down from the root, with how few and how many
  steps the way up takes. Here the first path of `dog`, as the first word of each sense.

```sh
ruby -rwords -e 'dog = Words::Wordnet.new.find("dog").nouns.first; puts dog.hypernym_paths.first.map { |sense| sense.words.first }.join(", "), dog.min_depth, dog.max_depth'
```

```text
entity, physical entity, object, whole, living thing, organism, animal, chordate, vertebrate, mammal, placental, carnivore, canine, dog
8
13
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

- How often a word turns up in the tagged corpus, which someone asked for back in 2011. It's `nil` where
  nothing was recorded.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.find("mouse").frequency'
```

```text
14
```

- A sense by its sense key, which is the name the tagged corpora keep: it goes on naming the same sense
  from one edition to the next, where a synset id names a byte offset in one edition's file. A key the
  dictionary doesn't hold answers `nil`.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; s = w.sense("mouse%1:05:00::"); puts s.synset_id, s.lemma'
```

```text
n02330245
mouse
```

- How similar two senses are: path similarity is one over the shortest path between them plus one,
  so a sense with itself scores 1.0, Wu-Palmer is twice the depth of the common ancestor they hang
  from over the steps each lies below it added to that depth twice, and Leacock-Chodorow scales the
  shortest path by the depth of the whole part of speech's taxonomy. The figures are NLTK's. The
  first `:lch` call reads the part of speech's data file once to measure that depth.

```sh
ruby -rwords -e 'w = Words::Wordnet.new; d = w.find("dog").nouns.first; c = w.find("cat").nouns.first; puts d.similarity(c, :path); puts d.similarity(c, :wup); puts d.similarity(c, :lch)'
```

```text
0.2
0.8571428571428571
2.0281482472922856
```

- The sentence frames a verb takes: each as WordNet writes it, with `----s` where the verb goes, so
  the caller inflects it. A sense with no frames answers an empty list.

```sh
ruby -rwords -e 'puts Words::Wordnet.new.find("chase").verbs.first.frames'
```

```text
Somebody ----s something
Somebody ----s somebody
Something ----s somebody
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
`Words::Wordnet.new(:pure, "/usr/share/wordnet")`. There are more examples in [examples.rb](examples.rb).

## Working on it

```sh
bundle install
bundle exec rspec --tag ~slow --tag ~nightly    # the fast tier: seconds, and no dictionary
bundle exec rubocop
```

The suite runs in three tiers, chosen by tag. The fast one is what an edit goes through and needs no
dictionary, since a small one is committed; the other two read a real one, which CI installs for them.

| Tier | Command | What it needs |
|---|---|---|
| fast | `bundle exec rake spec` | nothing |
| slow | `bundle exec rake spec:slow` | `WORDS_WORDNET=/path/to/WordNet-3.0/dict` |
| nightly | `bundle exec rake spec:nightly` | a whole dictionary, and a schedule rather than a change |

`bundle exec rake spec:all` runs every tier. A passing run prints its summary and one character per
example it ran, which comes to about a kilobyte; a failing one prints the example, its message and its
backtrace, and an example that is pending says why. A spec that takes more than five seconds is made
fast or tagged `slow`, so the fast tier keeps its wall.

Naming the second edition as well, `WORDS_OEWN=/path/to/oewn2025`, compares both editions in one run,
which is how any change to what the gem answers gets checked. `WORDS_OEWN_2026` names a 2026 copy for
the slow tier, which reads it as the release of that year. The nightly tier reads the copy a user
installs beside the release: `WORDS_DATAGEM=$(bundle exec ruby -rwords -e 'puts
Words::Data::DataGem.directory')` names the installed data gem's directory, and a run with all three
named compares that copy as well as both editions.

## Licence

MIT, see [LICENSE](LICENSE). The gem doesn't ship a dictionary: `words data install` fetches one along
with its own licence notice. [Where the data comes from, and what its licences
say](docs/data.md).
