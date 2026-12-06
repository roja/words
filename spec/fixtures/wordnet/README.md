# Fixture dictionary

An extract of Princeton WordNet 3.0, in the dictionary's own format, so the test suite can
open a dictionary without one being installed. It holds nouns, verbs, adjectives and an
adverb, with the senses of `animal`, `bat`, `dog`, `mouse`, `batty`, `outback` and `quickly`
and the synsets their relations point at.

Each file keeps the notice Princeton prints at its head, which is where the edition is
read from.

A synset's id begins with the byte offset it sits at in its data file, so the lines of this
extract leave gaps where the synsets it leaves out would be. The suite lays the lines out at
those offsets in a temporary copy before it reads a synset, rather than storing the gaps here.

The data is copyright 2006 by Princeton University and is redistributed under the terms
in [LICENSE](LICENSE), which travels with it.
