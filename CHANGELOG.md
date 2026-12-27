# Changelog

The changes a user of the gem sees. The released version is the one in `lib/words/version.rb`.

## Unreleased

- Open English WordNet 2023 and 2024 are refused, since their notices print the same year as the
  2025 release's and the gem cannot tell them apart from it. The 2025 release is still read, told by
  its data files, and a search or a pin of `oewn-2025` never reads a refused copy.
- A plain install of the `words-data-oewn` gem now reads Open English WordNet 2026, whose synset ids
  differ from 2025's. Sense keys do not differ, so a program that stores sense keys is unaffected and
  one that stores synset ids reads them from the edition it names. `WORDS_EDITION=oewn-2025` with
  `words-data-oewn` 2025.1.0 installed keeps a program on 2025: a pin chooses among the installed data
  gems, and a data gem whose version is not installed is passed over rather than read as another
  edition. The short name `oewn` now names 2026, and a pin of an edition no installed dictionary
  holds says which data gem version to install or which release to unpack.
- `Words::Wordnet#each_synset` and `#each_lemma` walk the whole dictionary without knowing the words
  first: `each_synset(:verb)` yields every verb sense in the order of its data file, and
  `each_lemma(:noun)` every noun lemma of the index, with the underscores of a compound read as
  spaces. Both read a line at a time, so a walk of the whole lexicon holds one sense at a time, and
  both answer an `Enumerator` when no block is given, so a random word is `each_lemma.to_a.sample`.
  With no part of speech the four are walked in turn, and a lemma that appears in more than one is
  answered once. A part of speech the dictionary has no file for raises `ArgumentError` naming the
  four.
- `Words::Synset#similarity` scores how close two senses are, by the measures it is asked for.
  `similarity(cat, :path)` answers path similarity, one over the shortest path between the two plus
  one, so a sense with itself is 1.0. The figures are NLTK's, including the root it simulates to
  join the trees of a pair where either sense is not a noun, which is why a noun and a verb are
  scored too. A measure the gem does not offer raises `ArgumentError` naming the ones it does.
- `similarity(cat, :wup)` answers Wu-Palmer similarity: twice the depth of the common ancestor the
  two senses hang from, over the steps each lies below it added to that depth twice. The first
  sense is the subsumer where it is the deepest common ancestor, otherwise the first by NLTK's
  synset name; the steps each sense lies below the subsumer are the shortest path distance to it,
  as NLTK measures them, so they may take a shorter way through another shared ancestor than the
  straight climb. A sense with itself is not always 1.0, since the score counts the steps below it. A sense
  inside a cycle of hypernym pointers answers `nil` rather than raising, and the figures are
  NLTK's, with the same simulated root that path similarity uses.
- `similarity(cat, :lch)` answers Leacock-Chodorow similarity: the negative logarithm of the
  shortest path between the two plus one over twice the depth of the whole part of speech's
  taxonomy, so a wide path can score below zero. The two senses must be written under one part of
  speech letter, so a satellite adjective and a head adjective, and a noun and a verb, raise
  `ArgumentError`. The depth is read the first time an `:lch` call asks for the part of speech, and
  kept for the dictionary after that; a dictionary whose hypernym pointers hold a cycle raises
  `BadWordnetDataset`. The figures are NLTK's.
- `Words::Synset#lowest_common_hypernyms` and `#shortest_path_distance` answer the two figures the
  similarity scores are built from, named as NLTK names them: the deepest senses both senses hang
  from, sorted by id, and the fewest steps a way up from one sense and down to the other takes, or
  `nil` where the two share no ancestor. A sense inside a cycle of hypernym pointers answers no
  lowest common hypernym, as NLTK does, and its distance never raises.
- `Words::Synset#frames` answers those same frames as WordNet writes them, with `----s` where the
  verb goes so the caller inflects it: `frames` gives the sentences of the whole sense and
  `frames(lemma)` those and the ones that lemma takes alone. A lemma the sense does not hold answers
  `nil`, and a sense that is not a verb answers `[]`.
- `Words::Synset#frame_ids` answers the sentence frames a verb's data line names, by number, as
  NLTK reads them: `frame_ids` gives the frames the whole sense takes, and `frame_ids(lemma)` gives
  those and the ones that lemma takes alone, both in the order the line writes them. A lemma the
  sense does not hold answers `nil`, and a sense that is not a verb answers `[]`.
- `Words::Synset#hypernym_paths`, `#min_depth` and `#max_depth` climb the hypernym tree, named as NLTK
  names them: every path from a root of the tree down to the sense, and the fewest and the most steps
  from a root down to it. A climb that meets a sense it has already met, which is what `restrain` and
  `inhibit` do in Princeton WordNet 3.0, raises `Words::BadWordnetDataset` naming the sense, rather
  than answering a path that has no root. `#root_hypernyms` answers the roots the climb reaches, in
  the order a depth-first walk finds them and none for a sense inside a cycle, and `#closure`
  answers every sense reachable by following one relation, each once, nearest first, and never the
  sense itself.
- Open English WordNet 2026 is read, and named `Open English WordNet 2026` where 1.0.0 read it as
  2025: its notice prints the release's year, which is what tells one release from another, and a
  notice naming a later year is refused rather than labelled with the year this version reads. A
  pin names the new release as `oewn-2026`. The 2023, 2024 and 2025 releases go on printing 2023 in
  their notices and go on being read as 2025.
- `Words::Wordnet#sense` reads a sense key back to the sense it names, which no call could do before
  although `Synset#sense_keys` wrote them: `sense("mouse%1:05:00::")` answers the synset that
  `index.sense` names for the key. A key is read in lower case and in either of the two spellings an
  edition writes one in, which is what Open English WordNet 2025 needs, since its export writes a
  lemma's hyphens doubled and its escaped characters where the gem writes both plainly. A key the
  dictionary holds no line for answers `nil`, and a dictionary that ships no `index.sense` is
  refused by the name of the file it is missing. A key whose lemma holds a character outside ASCII,
  which Open English WordNet writes in the lemma as it is, is found as its own bytes, so every key
  the index writes is read back.
- Two threads of one program can ask one dictionary for a sense at the same time. The copy each keeps
  outside the gem was written under a name the whole process shared, so the second writer deleted the
  first's file: a program that asked from several threads could be answered with `Errno::ENOENT` and
  keep no copy at all. Each writer now has its own name, and a copy already gone is not an error.
- The sense table kept beside a lookup index is checked against the `cntlist` its counts came from as
  well as the `index.sense` it was built from. A dictionary rebuilt in place with new counts in that
  file, its index untouched, was answered from the table built before it: the data gem's copy of Open
  English WordNet 2025 keeps every count in a `cntlist` beside an index that leaves them at zero, and
  a rebuild of it regenerates only that file. Such a dictionary is now read again, and one that ships
  no `cntlist` answers as it did.
- `Words::Synset#lemma` answers `nil` for a sense reached by its id or through a relation, which is
  what its documentation has always said it answers. Such a sense was found under no word, and
  asking it for the base form raised `NoMethodError`. A sense reached by a lookup answers as it did.
- `Words::Homographs#frequency` counts each of a word's senses once. An edition's index files list a
  synset once for each sense of the word inside it, and a count taken once per listing doubled the
  senses of those words: Open English WordNet 2025 has 47 such entries, and `utopian` was tagged 17
  times and answered 34. A lookup's `size`, its synsets and its senses answer as they did.
- The data gem carries Open English WordNet 2026 from `2026.1.0`. A machine that installs it after
  that version is published reads the 2026 edition, whose synset ids differ from 2025's where the
  edition renumbered them; sense keys do not change.

## 1.0.0 (7 December 2026)

### Upgrading from 0.4

A program written against 0.4.x goes on running. These are the calls that changed, and what to do
about each. A call whose answer is the same is answered silently: `Words::Wordnet.new(:tokyo)` is
the pure backend under its old name, and `bin/build_wordnet` takes `--quiet` and the dataset flags
and prints its one line, naming any flag that no longer means anything. If you see no warning,
nothing has to change. The other entries here change an answer, and each of those says so once on
standard error.

- `Words::Synset#evocations` answers a `Words::Evocations` again, from Princeton's evocation release,
  which is fetched rather than shipped: `words data install evocation`. Without that download it
  answers `nil` and says so once, which is what 0.4.6 answered on every machine without a dataset.
  A sense the release did not rate answers `nil` too, and says nothing. An entry answers what 0.4.6
  answered, `:destination` being the sense it points at, beside the sense key this version adds, and
  `#destinations`, `#destination_ids` and `#to_s` answer as they did: `evocations[20][:destination].
  words` is unchanged. A sense's company is also read from the dictionary itself, with `#relations`,
  `#derivationally_related_forms` and `#antonyms`, which needs nothing fetched.
- `Words::Wordnet.new(:tokyo)` is answered by the pure backend, silently. The Tokyo Cabinet
  backend and the `rufus-tokyo` dependency it was driven by are gone, and `:tokyo` is an accepted
  name for the backend that answers in its place, so a call written in 2010 goes on working
  without a word it would have to act on. A connector this version has never had is still refused
  with `Words::BadWordnetConnector`.
- `bin/build_wordnet` fetches a dictionary, where it built a dataset, and prints one line saying
  what it did. The name is kept because a script or an install note may still call it: it takes
  `--wordnet PATH` as before, installs an archive named there and reads a dictionary directory
  named there, and accepts `--quiet` and the dataset flags. A flag that no longer means anything
  is accepted without a warning and named in that line, so a 0.4.6 call such as
  `build_wordnet --build-tokyo` installs a dictionary and still prints one line.
  `words data install` does the same work from the command.
- The gem needs Ruby 3.1 or later. Version 0.4.6 named no version of its own.
- A lookup of an inflected word answers the senses of the word it comes from, where 0.4.6
  answered `nil`: `find("mice")` is `mouse`, in every part of speech the form can be read in.
  `Homographs#lemma` is that base form, and `#lemma(pos)` is the base form of one part of speech.
  A word the dictionary holds is answered as itself, and in a part of speech it does not hold it
  in, also as the base form it can be read as there: `find("abashed")` answers the adjective and
  the verb `abash`. That is what the reference reader answers, and it is more than 0.4.6 answered
  for such a word, which was the word's own senses alone.
- `Words::Synset#words` reports a satellite adjective's lemma without the `(a)`, `(p)` or `(ip)`
  the data file writes after it, so `fast(a)` reads `fast`. `#markers` reports the marker each
  lemma carries, for a program that wants it.
- `Words::Wordnet#synset(synset_id)` refuses an id the dictionary does not hold, where the
  connector's `synset` in 0.4.6 answered the synset that happened to lie at that offset. An id names a byte offset in one
  edition's data file, so a stored id that no longer resolves is a fault rather than a word: it
  raises `Words::BadWordnetDataset` and names the edition it read.
- A frequency is nil where no count is recorded: a sense the concordance never tagged, a word none
  of whose senses it tagged, and every sense of a dictionary that carries no counts, which includes
  Open English WordNet read from its release archive. 0.4.6 answered no frequency at all, so a
  program that treated zero as "not counted" asks `frequency.nil?` instead, and one that added
  frequencies up skips the nil it used to add as nothing.
- Opening a dictionary whose notice is not Princeton WordNet 3.0, Princeton WordNet 3.1 or Open
  English WordNet raises `Words::BadWordnetDataset` rather than reading it as though it were one
  of them. Name a dictionary of one of those editions.
- Opening a dictionary costs 0.19 to 0.24 seconds the first time in a process, which builds its
  lookup index and writes a copy, and tens of milliseconds after that; two opens hold about
  2 to 3 MB, where 0.4.6 read no index at all and took about a millisecond. The sense index is read
  once, when a sense key or a frequency is first asked for, and shared by every `Wordnet` opened
  over the same dictionary.

### Added

- `words data install evocation` fetches Princeton's evocation release, the human judgements about
  how close two senses are, and `Words::Synset#evocations` answers a `Words::Evocations` from it:
  `means`, `medians`, `size`, and the sense key of each entry, in the release's own order. The
  release carries a usage statement rather than a licence, so it is fetched at install time and no
  part of it ships in a gem; its `README.TXT` travels verbatim beside the files as the terms it is
  read under, and `docs/data.md` carries the citation it asks for.
- `words data install` fetches Princeton WordNet 3.0 into the user's own data
  directory and unpacks it there with the licence notice it travels under. A lookup finds it
  before the usual system locations, so a `gem install words` on a machine with nothing else
  installed answers out of the box. `WORDS_DATA_DIR` names the directory.
- `words data path`, `words data list` and `words version` report where dictionaries are kept,
  which ones this version fetches, and the version.
- `WORDS_EDITION`, and `Words::Wordnet.new(edition: ...)` for one object, pin the edition a lookup
  reads: `princeton-3.0`, `princeton-3.1` or `oewn-2025`. A pinned edition that is not installed is
  an error naming how to install it, because falling back to another edition answers a stored synset
  id with another word, or with none.
- `words edition` prints the edition and the directory a lookup will read, before it reads anything.
  `Words::Wordnet#edition` and `#edition_name` report the same from a program, and `#dictionary_path`
  names the directory.
- `Words::Data.install("princeton-3.0")` fetches a dictionary from a program rather than from the
  command, and answers with the directory it wrote.
- `Words::VERSION` carries the version, so a program can report it, and the gemspec reads it from
  there rather than from a file of its own.
- `Words::Wordnet#synset(synset_id)` reaches a synset by its id, without looking a word up first.
  This is danielrekshan's change from his fork of January 2012, folded in with thanks.
- `Words::Synset#definition` and `Words::Synset#examples` report the definition and the examples a
  gloss holds, one apart from the other. `#gloss` still reports the whole of it as before.
- Morphology: a lookup of an inflected word reaches its base form, so `find("mice")` answers with
  the senses of `mouse`. It reads the exception lists a dictionary ships (`noun.exc` and the like)
  and, for a form they do not hold, the rules of detachment WordNet documents. The form is
  answered in every part of speech it can be read in, as WordNet's own tools answer it:
  `find("dogs")` gives the noun's senses and the verb's, and `find("axes")` reaches `ax`, `axis`
  and `axe`.
- `Words::Wordnet#lemmatize` answers with the base form of a word: `lemmatize("mice")` is `"mouse"`.
  A word the dictionary holds is its own base form. Where it holds none, the form an exception
  list names comes before one the rules make, and among the rules a longer ending before a
  shorter one, so `lemmatize("was")` is `"be"`, and `lemmatize("does")` is `"do"` rather than the
  `doe` the shorter rule would give.
- `Words::Homographs#lemma` answers the base form of one part of speech when it is given one, and
  `Words::Synset#lemma` reports the base form the sense was found under in its own part of speech.
- `Words::Morphology` reads a dictionary's exception lists and applies the rules of detachment.
- Sense keys: `Synset#sense_keys` gives the key of each lemma of a synset (`mouse%1:05:00::`) and
  `Synset#sense_key(word)` gives one of them. A key is built from the line the sense is written on,
  as WordNet defines one; a dictionary that ships no sense index answers no key.
- Word frequencies, the feature asked for in 2011: `Synset#frequency` is how often the senses of a
  synset were tagged in the semantic concordance, added up over the lemmas it holds, and
  `Homographs#frequency` is how often the word looked up was tagged, or the one base form it was
  found under in each part of speech, and not the other words that share its synsets:
  `find("mouse").frequency` is 14.
- A sense no count is recorded for answers nil, and so does a word or a synset none of whose senses
  was tagged. Zero is not a count the concordance ever made, so it is not an answer: Open English
  WordNet ships no `cntlist` and writes a zero for every sense, and a dictionary read from its
  release archive therefore answers no count anywhere rather than zero everywhere.
- How far the counts reach, and how the editions differ. The gem carries Princeton's counts across
  by sense key, which reaches 34,767 of the data gem's 185,129 senses (18.8%); Princeton's own files
  carry counts for 35,478 of its 206,941. A count travels only to a sense the edition kept, so a
  word's frequency is not always the same on the two: `be` is 16,667 on Princeton WordNet 3.0 and
  15,969 on Open English WordNet 2025, and `above` is 54 and 41, where `mouse` is 14 and `dog` 44 on
  both.

### Changed

- A missing dictionary is reported with what to do about it: the complaint names
  `words data install`, the usual system locations, and the argument that names a dictionary
  somewhere else.
- `Words::Synset#words` reports a satellite adjective's lemma without the marker the data files
  write after it, so `fast(a)` reads `fast`, the way WordNet's own tools report it.
- `Words::Synset#lexical_category` is spelled as the word is spelled. `#lexical_catagory` is kept
  as a deprecated alias, so a call written against the old name goes on working.
- A lookup reads, in this order: the edition pinned; the dictionary the user's last
  `words data install` chose; a data gem's edition; then a dictionary the system installed. Installing
  `words-data-oewn` no longer takes over from a dictionary the user installed on purpose, and a data
  gem is found through the gemspecs installed on the machine, the ones a bundle with a path of its own
  would hide among them, so a program answers the same inside and outside a bundle.
- An edition is named with its year: `:oewn_2025` where the connector reported `:oewn`.
- `Words::Wordnet#synset(synset_id)` refuses an id no synset of the edition read begins at, naming the
  edition, rather than answering nil.

### Fixed

- `words data install` never writes outside the dictionary it installs: the archive is fetched
  into a temporary directory of its own, created exclusively, removed afterwards whether the fetch
  finished or not, and a link planted where an archive used to go is no longer followed.
- An install of a dictionary runs under a lock, one at a time, and unpacks the new copy beside the
  copy that is there and then names it in one rename of a small pointer file, so two installs at
  once both succeed and a program that resolves the dictionary during a re-install is given a whole
  copy rather than a directory that is briefly not there. The copy a re-install replaced is removed
  at the start of the next install, so a program that opened the dictionary during one goes on
  reading a copy that is there. On Windows, where a file another handle has open cannot be replaced
  or read, that little move and the read of it are tried again for a moment rather than failing the
  install or answering nothing.
- A cache file is made exclusively, as the archive a fetch writes is: a cache directory another
  account can write in, through `WORDS_CACHE_DIR` or `XDG_CACHE_HOME`, can no longer be used to
  overwrite a file with a cache by planting a link at the name the cache is written to.
- A dictionary is read from the top of the copy it is installed as. An archive that lays its data
  files out in a directory below that is refused, rather than unpacked and named as the copy to
  read, where no lookup could open it.
- A fetch or an install that cannot finish says what to do about it, in one line: a machine with
  no network or a proxy that says no is told about `https_proxy` and `HTTPS_PROXY` for an address
  served over TLS, and about installing an archive it already has, and a directory it cannot write
  is named. A proxy is read the way Ruby reads one for the address being fetched, so a TLS address
  is fetched through `https_proxy` or `HTTPS_PROXY` rather than only through `http_proxy`, and a
  host `no_proxy` names is fetched directly. Neither prints a stack trace.
- An archive is a dictionary only when it carries the data files and the licence they are read
  under, and one that lays its files out in directories under the data directory unpacks rather
  than failing. A dictionary that has lost one of its files is installed again rather than taken
  for whole.
- A lemma that holds a dot of its own is read whole. Only the last dot of a synset's entry
  separates the lemma from its lexical id, so `"H. pylori"`, `"a.m."` and `"d.o.a."` are no longer
  cut at every dot, and the sense keys of 444 synsets are named again.
- All three markers WordNet writes after a satellite adjective's lemma, `(a)`, `(p)` and `(ip)`,
  are dropped from the word, and `Words::Synset#markers` reports the one each lemma carries.
- A lemma whose letters are not ASCII is found. The index files are read as characters rather
  than as bytes, so Open English WordNet's `señor` and `provençal` answer rather than reading as
  words the dictionary does not hold.
- A word's frequency counts the word asked for. It used to add up every lemma of the synsets it
  shares, so `mouse` answered 21 rather than the 14 of its own senses, and `car` 91 rather than
  73.
- A synset's senses are read by the part of speech its id begins with as well as by the byte
  offset it sits at. Offsets are per data file, so 282 of them named two synsets of different
  parts of speech, and `entity`, `breathe`, `able` and `a cappella` each reported the same 106.
- `Words::Synset#lexical_ids` answers with the lexical ids of a synset's words rather than with
  the words themselves, and no longer overwrites the list of words when it is called first.
- `Words::Relation#relation_type?` answers whether a relation is of a given type, by its name or by
  the symbol the data files use, instead of failing on an undefined variable.
- The methods for each part of speech and each relation type are defined once, when the gem loads,
  rather than on the class for every object built out of the dictionary.
- `Words::Wordnet#synset` reads the synset its id names rather than whichever synset happens to lie
  at that offset: an id that lands in the licence at the head of a data file, or at no synset at
  all, is refused rather than answered with another word.
- A sense key is built from the line the sense is written on, as WordNet defines one: the lemma,
  the number of its part of speech, the lexicographer's file and the lemma's own id. It used to be
  read out of `index.sense`, which names one key for a synset that holds two lemmas spelled alike:
  eight senses reported another sense's key rather than their own. A dictionary that ships no sense
  index still answers no key.
- A definition leaves out the examples a gloss quotes, the punctuation that held them, and the
  name they were quoted from: a gloss of `having or showing distrust; "a man of distrustful
  nature"- B.N.Cardozo` reads as `having or showing distrust`, where 0.4.6 kept the name and the
  punctuation. A phrase a gloss quotes inside brackets is quoted rather than said, so it goes with
  the examples and what the file leaves of the bracket stays: `significant progress (especially in
  the phrase "make a dent")` reads as `significant progress (especially in the phrase )`, as
  WordNet's own reader answers it. Every sense whose gloss carried a quoted example or a
  bracketed aside reads differently from 0.4.6, all of them by this rule; the rest read as they
  did.

### Removed

- The Tokyo Cabinet backend and the `rufus-tokyo` dependency.
- The evocation dataset from the gem: the WordNet Evocation Project no longer publishes it, so this
  version fetches the plain-text release Princeton still serves when `words data install evocation`
  is run, and ships none of it. `Words::Wordnet#evocations?` answers whether it is installed.
- The `build_wordnet` command, which wrote into the installed gem.
