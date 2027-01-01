# Evidence

The readings behind each headline claim: the typical value, its interval, the measure's error against its reference, and the worst case across the runs. Every figure carries the revision and date it was taken at.

## correctness coverage

the same answers as WordNet's own tools, on every edition it reads

Measure: N of M terms agreeing with an outside WordNet reader, comparing senses, definitions, examples, sense keys and sense-key lookups, hypernym paths and depths, the three similarity scores, verb frames and relations, on each edition. Compared against: NLTK 3.10.4's WordNetCorpusReader, morphology on, over the same dictionary.

### terms agreeing, of the 229 checked

Typical 229, interval 229 to 229, measure error 0, worst case 229 (revision 95c5b73365bfb4c8b993e01969cfe14305b250e1, 2026-12-08).

## lookup latency

quick enough for interactive use, and the first open paid once

Measure: median lookup time, first-open time and the memory of two opens, on Princeton WordNet 3.0 and on Open English WordNet 2025, medians of three runs in one sitting. Compared against: rwordnet 2.0.0 on the same data files, Ruby-WordNet 1.3.1 on its own copy of Princeton WordNet 3.1, and the gem as it stood before this release (master b4a0d25).

### first lookup of a word, ms

Typical 1, interval 0.6 to 1.7, measure error 0.55, worst case 1.7 (revision 77adf07233a871bee7fec5b6a8bac8269c61361d, 2026-12-07).

## works anywhere

no system packages needed: the gem fetches its own dictionary

Measure: CI installs the built gem and runs the README's quick start on each system with nothing preinstalled. Compared against: the three systems the brief names: Linux, macOS and Windows.

### systems installed and quick started, of 3

Typical 3, interval 3 to 3, measure error 0, worst case 3 (revision 65167f36de5c7ca5cd3692717870cd80cd48e42c, 2026-12-11).
