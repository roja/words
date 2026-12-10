#!/usr/bin/env python3
"""Run the recorder's own readers over a fixture dictionary, and print what they answered.

`record_lexicon.py` records a whole dictionary through NLTK, and it imports NLTK inside `main`, so
every reader above that line can be run over a small fixture with a stand-in reader in place of
NLTK's. This script is that run: `spec/support/recorder_fixture.rb` writes the fixture and calls it
with the directory to read and the directory the recorder is in.

It is run with `-S` and `-I`, so no site-packages are reachable: an import of NLTK in the recorder,
at module level, would fail here rather than on a machine that has one.
"""

import json
import os
import sys

PARTS = [("noun", "n"), ("verb", "v"), ("adj", "a"), ("adv", "r")]


class Synset:

    def __init__(self, offset, pos):
        self._offset = offset
        self._pos = pos

    def offset(self):
        return self._offset

    def pos(self):
        return self._pos


class Sense:

    def __init__(self, name, synset):
        self._name = name
        self._synset = synset

    def name(self):
        return self._name

    def synset(self):
        return self._synset


def listings(directory):
    """The senses each index file lists, by lemma and part of speech, once per listing."""
    found = {}
    for part, _ in PARTS:
        path = os.path.join(directory, "index." + part)
        if not os.path.exists(path):
            continue
        with open(path) as handle:
            for line in handle:
                fields = line.split()
                for offset in [field for field in fields[2:] if len(field) == 8 and field.isdigit()]:
                    found.setdefault((fields[0], fields[1]), []).append(int(offset))
    return found


class StandIn:
    """The two questions the recorder asks a reader: a word's base form, and the senses it answers.

    The stand-in answers them as the dictionary's own files do, which is what the reader answers: an
    exception list's base first, then the word itself where an index lists it, and every listing of a
    word as an answer of its own.
    """

    def __init__(self, directory):
        self._listings = listings(directory)
        self._exceptions = {}
        for part, pos in PARTS:
            path = os.path.join(directory, part + ".exc")
            if not os.path.exists(path):
                continue
            with open(path) as handle:
                for line in handle:
                    fields = line.split()
                    if len(fields) > 1:
                        self._exceptions[(fields[0], pos)] = fields[1]

    def morphy(self, form, pos):
        base = self._exceptions.get((form, pos))
        if base is not None:
            return base
        return form if (form, pos) in self._listings else None

    def lemmas(self, name, pos):
        return [Sense(name, Synset(offset, pos)) for offset in self._listings.get((name, pos), [])]


# The counts of the fixture's senses, which its index holds, handed to the frequency reader so that
# the base-form rule is compared on its own rather than also where a count is read from.
COUNTS = {("v", 45678, "abandon"): 30, ("a", 9183, "abandoned"): 1, ("n", 91013, "canvass"): 2}


def main():
    directory, support = sys.argv[1], sys.argv[2]
    sys.path.insert(0, support)

    import record_lexicon as recorder

    reader = StandIn(directory)
    tagged = recorder.lemma_counts(directory)
    print(json.dumps({
        "base_form": recorder.lemma_count_line("abandoned", reader, COUNTS),
        "one_listing": recorder.lemma_count_line("canvass", reader, COUNTS),
        "counts": dict(line.split("\t") for line in recorder.count_lines(directory)),
        "tags": {"%s|%d|%s" % key: count for key, count in tagged.items()},
        "from_index": {word: recorder.lemma_count_line(word, reader, tagged).split("\t")[1]
                       for word in ("above", "idle", "dog", "3-hitter")},
    }))
    return 0


if __name__ == "__main__":
    sys.exit(main())
