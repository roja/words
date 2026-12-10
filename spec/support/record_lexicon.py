#!/usr/bin/env python3
"""Record what an outside reader answers for a whole WordNet dictionary.

The suite compares a dictionary against this recording rather than against the reader itself,
because the reader is Python and the dictionary is a hundred thousand senses. Nothing of the
dictionary is copied into the repository: each block of answers is reduced to a digest, and
`spec/lexicon_spec.rb` computes the same digests from this gem and names the block that differs.

Usage, with NLTK and a dictionary of the edition wanted:

    python3 spec/support/record_lexicon.py --dictionary DIR --edition princeton-3.0 \\
        --out spec/fixtures/golden

The dictionary directory is the one holding data.noun and index.sense. NLTK's own data directory
lookup is not used: the reader is pointed at the files given, so the recording is of that edition.
Three things NLTK needs are not in every release: a `lexnames` file (the standard list, carried by
any WordNet distribution), a `cntlist.rev` (absent where the edition carries no counts, which an
empty file says), and a directory nothing but its owner can write.

A block is written to a file of its own, `lexicon-<block>-<edition>.json`, and each file names the
edition, the reader and how many answers the block holds: a block that grew past a file's size is
then a file of its own rather than a fixture a diff cannot be read in.

`--copy` names the copy of the edition the recording is made over, and writes it into the file. The
release is the default and has no suffix on the file's name; any other copy has one, so the data
gem's copy of Open English WordNet 2025 is `lexicon-<block>-oewn-2025-data-gem.json` beside the
release's `lexicon-<block>-oewn-2025.json`. The two copies of one edition answer a different count
for 34,767 senses, so a block that did not say which copy it was of would report the copy as the
gem's fault. A block that names no copy was recorded before this option, and is of its edition's
release.

A digest covers `SYNSET_BLOCK` sense lines, `LEMMA_BLOCK` lemma lines, `FORM_BLOCK` form lines,
`COUNT_BLOCK` count lines, `FREQUENCY_BLOCK` lemma counts or `RELATION_BLOCK` relation lines, and each
line is the one `spec/support/lexicon.rb` builds: fields joined by a tab, entries inside a field by
\\x1f.

A lemma line is the answer to the lookup a program makes, which is the reader's own lookup with its
morphology on: the senses a word is in, and the senses of the word it is an inflection of.

A form line is every form the four exception lists name, by the base each part of speech went to and
the senses a lookup of the form answers. The lemma block asks only after the words the index files
name, and a form the index does not name is asked after nowhere else, so this is where the
dictionary's own exception lists are compared. The base is the one the part of speech was read
under rather than every base a list gives, since the senses of both are one answer. It is written as
the reader presents a lemma, with spaces for the underscores an index writes. The senses are a set in
the order of their ids, as the lemma line's are.

A frequency line is a lemma and how often the dictionary's own index, `index.sense`, says it was
tagged: the counts of the senses a lookup of the lemma answers, added up, and nothing where no sense
was counted. A word reached through another base form is given the base form's counts in the part of
speech it was reached for, since a count hangs from a sense key and the sense answered is the base's;
861 lemmas of Princeton WordNet 3.0's index and 628 of Open English WordNet 2025's are also forms the
exception lists name, and those are the lemmas the rule changes. The counts are read from the index
rather than from the reader's own `Lemma.count()`, which reads `cntlist.rev` and answers nothing for a
satellite whose count the index records: the index is the source the counts block reads too.

A copy of an edition can keep its counts outside its index. The data gem's copy of Open English
WordNet 2025 writes a zero against every one of `index.sense`'s 185,129 senses and counts 34,767 of
them in a `cntlist` beside it, and the gem fills a zero from that list. Both count blocks read the
same rule as the gem, so a sense the index leaves at zero is counted by the list, and a copy that has
no list answers nothing for it, as the release of that edition does.

A relation line is every pointer a sense holds, named by the reader's own name for that pointer and
answered by the sense it points at. The reader files a pointer between two words against the lemma
rather than the synset, so both places are read and one line holds the two of them together, and a
pointer is recorded by the pair of senses it joins rather than by the words, since the two readers
attribute such a pointer to a word differently. A participle of a verb is left out: the reader has
no answer for that pointer. So is a pointer of a type the reader answers only between two senses,
where the files write it against a word of each: the reader holds it and shows it nowhere.

A count line is a reading of the dictionary's own `index.sense`, which names every sense with the
number of times it was tagged in the semantic concordance: one line for each sense the data files
name, holding the counts of the senses naming it added up, and nothing where no key counted one,
which is the gem's nil. It needs no reader, so it is recorded from the file alone. It is the reading
that is checked here, not the rule by which a word reached through another base form is given a
count: `find("bagging")` answers its noun sense from its own entry and its verb senses from `bag`,
and a recorder that applied that rule would only be a second copy of it. A word's count is compared
by `spec/frequency_lookup_spec.rb`, over the words it records.

The reader adds a noun rule the dictionary's own morphological rules do not have, which answers a
word of its own making: it reaches `graf` for `graves`, a word the dictionary does not hold. The
recording takes that rule out, so that both sides apply the dictionary's rules. It changes the
answer for one lemma of Princeton WordNet 3.0's index and for none of Open English WordNet 2025's.
"""

import argparse
import hashlib
import json
import os
import re
import sys

SYNSET_BLOCK = 500
LEMMA_BLOCK = 1000
FREQUENCY_BLOCK = 1000
FORM_BLOCK = 500
COUNT_BLOCK = 500
RELATION_BLOCK = 500
FILES = ["noun", "verb", "adj", "adv"]
FIELD = "\t"
ENTRY = "\x1f"
READER = "NLTK 3.10.4 WordNetCorpusReader"

# The accessors the reader answers a synset's relations by, in its own names for them: the name is
# what the line records, so a pointer is compared under the name the reader gives it.
SYNSET_RELATIONS = [
    "hypernyms", "instance_hypernyms", "hyponyms", "instance_hyponyms", "member_holonyms",
    "substance_holonyms", "part_holonyms", "member_meronyms", "substance_meronyms",
    "part_meronyms", "topic_domains", "in_topic_domains", "region_domains", "in_region_domains",
    "usage_domains", "in_usage_domains", "attributes", "entailments", "causes", "also_sees",
    "verb_groups", "similar_tos",
]
# The accessors a pointer between two words is answered by, on the lemma rather than the synset. The
# reader answers some of these on the synset too, so both places are read and the line holds one
# entry for each pair of senses.
LEMMA_RELATIONS = [
    "antonyms", "derivationally_related_forms", "pertainyms", "also_sees", "topic_domains",
    "in_topic_domains", "region_domains", "in_region_domains", "usage_domains", "in_usage_domains",
]


def definition_of(text):
    """The definition a gloss gives: no examples quoted after it, no names they were quoted from.

    The same rule `Words::Gloss.definition` applies, to the answer the reader gives, which is the
    gloss with its examples already taken out.
    """
    text = re.sub(r'"[^"]*"', "", text or "")
    if '"' in text:
        text = text.split('"')[0]
    while True:
        stripped = re.sub(r"(?:[;,:]\s*)+-\s*[^;]*", "", text)
        if stripped == text:
            return text.rstrip(" \t\r\n\f\v;,\"'(")
        text = stripped


def sense_ids(directory):
    """Every sense a dictionary holds, as type letter and offset, in the order of its data files."""
    ids = []
    for part in FILES:
        path = os.path.join(directory, "data." + part)
        if not os.path.exists(path):
            continue
        with open(path, "rb") as handle:
            for line in handle:
                fields = line.split()
                if len(fields) < 3 or not fields[0].decode().isdigit() or len(fields[0]) != 8:
                    continue
                ids.append(fields[2].decode() + fields[0].decode())
    return sorted(ids)


def index_lemmas(directory):
    """Every lemma the index files name, once each, in the spelling the index writes it."""
    lemmas = set()
    for part in FILES:
        path = os.path.join(directory, "index." + part)
        if not os.path.exists(path):
            continue
        with open(path, "rb") as handle:
            for line in handle:
                fields = line.split()
                if len(fields) > 1:
                    lemmas.add(fields[0].decode())
    return sorted(lemmas)


def synset_line(identifier, synset):
    lemmas = [lemma.name().replace("_", " ") for lemma in synset.lemmas()]
    keys = [lemma.key() for lemma in synset.lemmas()]
    return FIELD.join([
        identifier,
        definition_of(synset.definition()),
        ENTRY.join(lemmas),
        ENTRY.join(keys),
        ENTRY.join(synset.examples()),
    ])


def pos_letter(part):
    """The letter a lemma's senses are compared under: a satellite adjective is an adjective."""
    return "a" if part == "s" else part


def index_id(identifier):
    """The id a sense is compared under: the letter the dictionary's index files list it with."""
    return pos_letter(identifier[0]) + identifier[1:]


def index_ids(directory):
    """Every sense a dictionary holds, by the index files' letter, in the order of their ids."""
    return sorted({index_id(identifier) for identifier in sense_ids(directory)})


def sense_id(synset):
    """The id of the sense a pointer points at, under the index files' letter."""
    return "%s%08d" % (pos_letter(synset.pos()), synset.offset())


def lemma_line(lemma, reader):
    """The line one lemma is compared by: the lemma, and the senses a lookup of it answers."""
    ids = sorted({"%(pos)s%(offset)08d" % {"pos": pos_letter(synset.pos()), "offset": synset.offset()}
                  for synset in reader.synsets(lemma)})
    return FIELD.join([lemma, ",".join(ids)])


def forms(directory):
    """Every form a dictionary's exception lists name, once each, in the spelling they write it."""
    found = set()
    for part in FILES:
        path = os.path.join(directory, part + ".exc")
        if not os.path.exists(path):
            continue
        with open(path, "rb") as handle:
            for line in handle:
                fields = line.decode().split()
                if len(fields) > 1:
                    found.add(fields[0])
    return sorted(found)


def form_line(form, reader):
    """The line one form is compared by: the form, the base each part of speech went to and senses.

    The base of a part of speech is the one that part of speech was read under, which is what the
    reader's own lookup answers with, rather than every base an exception list gives: the senses of
    both are one answer. It is written as the reader presents a lemma, with spaces for the
    underscores an index writes, since the two sides are compared by what a program is shown. The
    senses are a set in the order of their ids, as the lemma block records them, because an index
    that lists one sense of a word twice names one sense.
    """
    bases = []
    ids = set()
    # The parts of speech in the order the reader tries them, so a form read in more than one of
    # them is compared by the same bases either side.
    for pos in ("n", "v", "a", "r"):
        base = reader.morphy(form, pos)
        if base is None:
            continue
        bases.append("%s:%s" % (pos, base.replace("_", " ")))
        ids.update(sense_id(synset) for synset in reader.synsets(form, pos))
    return FIELD.join([form, ENTRY.join(sorted(bases)), ",".join(sorted(ids))])


# The characters Open English WordNet 2025's export escapes in a sense key, and what each stands for.
ESCAPES = {"-apos-": "'", "-sol-": "/", "-plus-": "+"}


def compared_lemma(name):
    """A lemma as both sides compare one: lowercase, a key's escapes read back, one hyphen for a run.

    A sense key is not the data files' spelling of a lemma. Open English WordNet 2025's export writes
    a hyphen inside a lemma as two, so `3--hitter%1:04:00::` is the lemma `3-hitter`, and it escapes a
    character it cannot write plainly, so `-apos-hood%1:14:01::` is `'hood`: 7,729 of that edition's
    keys hold the first, and the edition's whole index the second. The gem reads a key's lemma back
    this way before it compares one with a word of a synset (`Words::SenseIndex.normalise_lemma`), and
    both sides here do, so that a word whose lemma holds a hyphen or an escaped character is counted
    rather than answered as nothing. Princeton WordNet 3.0's keys write both plainly, so this changes
    nothing for it.
    """
    lemma = name.replace(" ", "_").lower()
    for escape, character in ESCAPES.items():
        lemma = lemma.replace(escape, character)
    return re.sub(r"-+", "-", lemma)


# The letter a sense key's first digit stands for: 5 is a satellite adjective, which is counted with
# the adjectives, as the counts block counts it and as the gem reaches it.
KEY_LETTERS = {"1": "n", "2": "v", "3": "a", "4": "r", "5": "a"}
# The letter a synset's part of speech is kept under here, satellites with the adjectives.
PART_LETTERS = {"n": "n", "v": "v", "a": "a", "s": "a", "r": "r"}


def count_of(fields):
    """The count a sense's line in `index.sense` writes, and zero for a line that writes none.

    The gem reads the column the same way: a line shorter than the count is a sense nothing tagged,
    which is a zero and then the copy's `cntlist`.
    """
    return int(fields[3]) if len(fields) > 3 else 0


def carried_counts(directory):
    """The counts a copy carries in a `cntlist` beside its index, by sense key.

    The file writes the count first, then the key, then the part of speech. A copy that has none
    answers an empty reading, so a sense the index leaves at zero is counted by nothing.
    """
    counts = {}
    path = os.path.join(directory, "cntlist")
    if not os.path.exists(path):
        return counts

    with open(path, "rb") as handle:
        for line in handle:
            fields = line.split()
            if len(fields) > 1:
                counts[fields[1].decode()] = int(fields[0])
    return counts


def tagged(key, count, carried):
    """How often one sense was tagged: the index's own count, or the copy's list where it gives none.

    A copy of an edition can leave every count of its index at zero and carry them in a `cntlist`
    beside it, which the gem fills a zero from (`Words::SenseTable::Builder#counted`). The rule here
    is that one, so that a recording of such a copy answers what the gem answers for it.
    """
    count = int(count)
    return count or carried.get(key, 0)


def lemma_counts(directory):
    """How often each lemma of each sense was tagged, read from the dictionary's own `index.sense`.

    One entry for every sense key the index holds, by the part of speech, the offset and the lemma the
    key names, so that a count can be taken for one word of a synset rather than for the synset. The
    key is lowercased: the index writes every key in lower case and the data files write a proper noun
    as the dictionary spells it, `South_Dakota`, and the gem's own lookup treats the two as one word.

    The index is the source rather than the reader's `Lemma.count()`, which reads `cntlist.rev` and
    misses counts the index records: `above%5:00:00:preceding:00` holds 13 there, and `cntlist.rev`
    spells that key with the data file's own `(a)` marker in the lexicographer field, which the
    reader's key never carries. It is the same reading the counts block compares, so the two blocks
    cannot disagree about what a sense is counted as. A sense the index leaves at zero is counted by
    the copy's `cntlist`, where it has one, and a lemma is keyed as the gem reads one, since a key
    spells a hyphen and an escaped character its own way (`compared_lemma`).
    """
    counts = {}
    carried = carried_counts(directory)
    path = os.path.join(directory, "index.sense")
    if not os.path.exists(path):
        return counts

    with open(path, "rb") as handle:
        for line in handle:
            fields = line.split()
            if len(fields) < 2:
                continue
            lemma, _, rest = fields[0].decode().partition("%")
            letter = KEY_LETTERS.get(rest[0]) if rest else None
            if letter is None:
                continue
            entry = (letter, int(fields[1]), compared_lemma(lemma))
            counts[entry] = counts.get(entry, 0) + tagged(fields[0].decode(), count_of(fields), carried)

    return counts


def lemma_count_line(lemma, reader, counts):
    """The line one lemma is compared by for its frequency: the lemma, and how often it was tagged.

    A lemma's count is the counts of the senses a lookup of it answers added up, and a lemma no sense
    of which was counted answers nothing, which the gem answers as nil rather than as a count of zero.

    The lookup is the reader's own with its morphology on, as the lemma line's is, so a word reached
    through another base form is given the base's counts in the part of speech it was reached for.
    `reader.lemmas(word)` answers only the entries the index files name under that word, so the base
    is taken first: without it the line answers the counts of one spelling where the lookup answers
    the senses of the form it comes from, and the two disagree for every word the exception lists
    name, which is 861 lemmas of Princeton WordNet 3.0's index.

    A sense is added once however many times the lookup answers it. A word the index files twice in
    one part of speech, as `canvass` is filed as a noun twice, is answered once for each filing, and
    adding the sense again for the second filing counts it twice: `canvass` answers 2 in the
    dictionary's index and 4 by that sum.
    """
    senses = set()
    for pos in ("n", "v", "a", "r"):
        base = reader.morphy(lemma, pos)
        if base is None:
            continue
        for found in reader.lemmas(base, pos):
            synset = found.synset()
            letter = PART_LETTERS.get(synset.pos(), synset.pos())
            senses.add((letter, synset.offset(), compared_lemma(found.name())))
    total = sum(counts.get(sense, 0) for sense in senses)
    return FIELD.join([lemma, str(total) if total else ""])


def count_lines(directory):
    """The line one sense is compared by for its count: its id, and how often its senses were tagged.

    A reading of the dictionary's own `index.sense`, over the senses the data files name, so that a
    sense whose key the index does not hold answers nothing either side. A satellite adjective is
    compared under the adjectives' letter, which is the letter the data file and the gem both reach
    it by. A sense the index leaves at zero is counted by the copy's `cntlist`, where it has one, as
    the gem counts it.
    """
    reading = {}
    carried = carried_counts(directory)
    path = os.path.join(directory, "index.sense")
    if os.path.exists(path):
        with open(path, "rb") as handle:
            for line in handle:
                fields = line.split()
                if len(fields) < 2:
                    continue
                key, offset = fields[0].decode(), fields[1].decode()
                part = key.split("%")[1][0]
                # The first digit of a sense key names the part of speech: 5 is a satellite
                # adjective, which is compared with the adjectives.
                letter = {"1": "n", "2": "v", "3": "a", "4": "r", "5": "a"}.get(part)
                if letter is None:
                    continue
                identifier = letter + offset
                reading[identifier] = reading.get(identifier, 0) + tagged(key, count_of(fields), carried)

    identifiers = index_ids(directory)
    return [FIELD.join([identifier, str(reading[identifier]) if reading.get(identifier) else ""])
            for identifier in identifiers]


def relation_line(identifier, synset):
    """The line one sense is compared by for its relations: its id, and every pointer it holds.

    Each entry is the reader's own name for the pointer and the sense it points at, sorted, so a
    pointer read from the wrong column or one that points at a sense the file no longer gives it
    differs. A pointer the two readers agree to read from different places is one entry either way:
    the entries are a set, since a pointer can be visible from both the synset and a lemma.
    """
    entries = {("%s:::%s" % (name, sense_id(other)))
               for name in SYNSET_RELATIONS
               for other in getattr(synset, name)()}
    for lemma in synset.lemmas():
        for name in LEMMA_RELATIONS:
            for other in getattr(lemma, name)():
                target = other.synset() if hasattr(other, "synset") else other
                entries.add("%s:::%s" % (name, sense_id(target)))
    return FIELD.join([identifier, ENTRY.join(sorted(entries))])


def relation_lines(directory, located):
    """The line each sense is compared by for its relations, keyed by the index files' id.

    A sense the reader does not answer is left out, as it is from the sense block.
    """
    return [relation_line(identifier, located[identifier])
            for identifier in index_ids(directory) if identifier in located]


def digests(lines, size):
    return [
        hashlib.sha256(("\n".join(block) + "\n").encode()).hexdigest()
        for block in (lines[start:start + size] for start in range(0, len(lines), size))
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dictionary", required=True, help="directory holding data.noun and index.sense")
    parser.add_argument("--edition", required=True, help="the edition, as the fixture names it")
    parser.add_argument("--copy", default="release",
                        help="which copy of the edition this is: release, or data-gem")
    parser.add_argument("--out", required=True, help="the directory to write a digest file of each block to")
    parser.add_argument("--lines", help="where to write the lines themselves, to read a block that differs")
    arguments = parser.parse_args()

    import nltk.data
    from nltk.corpus.reader.wordnet import WordNetCorpusReader

    # Recent NLTK reads only from the directories it is told about, so the one given is named to it
    # before the reader is pointed at it.
    directory = os.path.abspath(arguments.dictionary)
    nltk.data.path.insert(0, directory)

    reader = WordNetCorpusReader(directory, None)

    # The noun rule the dictionary does not have, taken out of the reader's table before any lookup:
    # it answers "graf" for "graves", which is a word the dictionary does not hold.
    noun_rules = WordNetCorpusReader.MORPHOLOGICAL_SUBSTITUTIONS["n"]
    WordNetCorpusReader.MORPHOLOGICAL_SUBSTITUTIONS["n"] = [rule for rule in noun_rules
                                                            if rule != ("ves", "f")]

    located = {}
    for synset in reader.all_synsets():
        part = synset.pos()
        located["%s%08d" % (part, synset.offset())] = synset

    sense_lines = [synset_line(identifier, located[identifier]) for identifier in sense_ids(arguments.dictionary)
                   if identifier in located]

    lemma_lines = [lemma_line(lemma, reader) for lemma in index_lemmas(arguments.dictionary)]

    form_lines = [form_line(form, reader) for form in forms(arguments.dictionary)]

    counts = count_lines(arguments.dictionary)

    sense_counts = lemma_counts(arguments.dictionary)
    frequencies = [lemma_count_line(lemma, reader, sense_counts)
                   for lemma in index_lemmas(arguments.dictionary)]

    # A sense is keyed by the letter the index files list it with, since that is the letter the
    # gem's side reaches the same sense by.
    relations = relation_lines(arguments.dictionary,
                               {index_id(identifier): synset for identifier, synset in located.items()})

    for name, size, lines in [("senses", SYNSET_BLOCK, sense_lines),
                              ("lemmas", LEMMA_BLOCK, lemma_lines),
                              ("forms", FORM_BLOCK, form_lines),
                              ("counts", COUNT_BLOCK, counts),
                              ("frequencies", FREQUENCY_BLOCK, frequencies),
                              ("relations", RELATION_BLOCK, relations)]:
        recorded = {
            "edition": arguments.edition,
            "copy": arguments.copy,
            "reader": READER,
            "count": len(lines),
            "block": size,
            "digests": digests(lines, size),
        }
        # The release answers to the edition's own name, so that the recordings made before this
        # option was one still name the file they do.
        suffix = "" if arguments.copy == "release" else "-" + arguments.copy
        path = os.path.join(arguments.out, "lexicon-%s-%s%s.json" % (name, arguments.edition, suffix))
        with open(path, "w") as handle:
            json.dump(recorded, handle, indent=1, sort_keys=True)
            handle.write("\n")

    if arguments.lines:
        with open(arguments.lines, "w") as handle:
            for line in sense_lines:
                handle.write(line + "\n")
            for line in lemma_lines:
                handle.write(line + "\n")
            for line in form_lines:
                handle.write(line + "\n")
            for line in frequencies:
                handle.write(line + "\n")
            for line in counts:
                handle.write(line + "\n")
            for line in relations:
                handle.write(line + "\n")

    print("%s: %d senses, %d lemmas, %d forms, %d counts, %d lemma frequencies, %d senses' relations, "
          "written to %s" % (arguments.edition, len(sense_lines), len(lemma_lines), len(form_lines),
                            len(counts), len(frequencies), len(relations), arguments.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
