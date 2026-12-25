# Fixture dictionary

An extract of Princeton WordNet 3.0, in the dictionary's own format, so the test suite can
open a dictionary without one being installed. It holds nouns, verbs, adjectives and an
adverb, with the senses of `animal`, `bat`, `dog`, `mouse`, `batty`, `outback` and `quickly`,
of `abounding` and `galore` (whose lemma carries an `(ip)` marker), of `a.m.`, `d.o.a.` and
`Heliobacter pylori` (whose lemmas carry dots), of `pound` (whose lemma carries the lexical id
`a`, so a sense key's id field reads above nine), and the synsets their relations point at.

The extract also holds every synset on the way to the root from each synset it holds, for the
hypernym walks.

One noun line, `regular_pentagon`, quotes a degree sign in its gloss, so the suite reads a data
line holding bytes above ASCII and checks that it comes back as UTF-8 whatever locale the process
runs in.

Each file keeps the notice Princeton prints at its head, which is where the edition is
read from.

A synset's id begins with the byte offset it sits at in its data file, so the lines of this
extract leave gaps where the synsets it leaves out would be. The suite lays the lines out at
those offsets in a temporary copy before it reads a synset, rather than storing the gaps here.

The data is copyright 2006 by Princeton University and is redistributed under the terms
in [LICENSE](LICENSE), which travels with it.
