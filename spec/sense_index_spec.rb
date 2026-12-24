# frozen_string_literal: true

RSpec.describe Words::SenseIndex do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }
  let(:index) { described_class.open(fixture) }

  def dictionary_without_a_sense_index
    Dir.mktmpdir("words-senses").tap do |dir|
      FileUtils.cp_r("#{fixture}/.", dir)
      FileUtils.rm(File.join(dir, "index.sense"))
      (@temporary ||= []) << dir
    end
  end

  # A sense index holding the lines given, and nothing else.
  def index_with(lines)
    dir = Dir.mktmpdir("words-sense-lines")
    (@temporary ||= []) << dir
    File.write(File.join(dir, "index.sense"), lines.join)
    described_class.open(dir)
  end

  after { Array(@temporary).each { |dir| FileUtils.remove_entry(dir) } }

  describe "the senses of a synset" do
    it "reads a sense key, its number and its count" do
      expect(index.senses("n02330245"))
        .to eq [{ "key" => "mouse%1:05:00::", "number" => 1, "count" => 14 }]
    end

    it "reads the senses of a lemma with more than one in a synset, in the order numbered" do
      expect(index.senses("n00458456").map { |sense| sense["key"] })
        .to eq %w[at-bat%1:04:00:: bat%1:04:00::]
    end

    # A synset's lemmas usually share their sense number, so the number cannot order them. The
    # senses come back in the order the index file holds them, which is what a reader that scans
    # the file answers, rather than in the order the table's own sort would put them.
    it "keeps a synset's senses in the order the index file holds them" do
      shared = index_with(["zebra%1:05:00:: 00001740 1 9\n",
                           "aardvark%1:05:00:: 00001740 1 0\n",
                           "mule%1:05:00:: 00001740 1 4\n"])

      expect(shared.senses("n00001740").map { |sense| sense["key"] })
        .to eq %w[zebra%1:05:00:: aardvark%1:05:00:: mule%1:05:00::]
    end

    it "reads a satellite adjective's key, which names the head it hangs from" do
      expect(index.senses("s00020103").map { |sense| sense["key"] })
        .to eq %w[outback%5:00:00:inaccessible:00 remote%5:00:00:inaccessible:00]
    end

    it "reads a synset from either part of speech letter a satellite is given" do
      expect(index.senses("a00020103")).to eq index.senses("s00020103")
    end

    it "answers nothing for a synset the index does not hold" do
      expect(index.senses("n99999999")).to eq []
    end

    # Byte offsets are per data file, so the same offset names a different synset in each part of
    # speech: at 00001740 the noun is "entity", the verb "breathe", the adjective "able" and the
    # adverb "a cappella". A sense belongs to the synset its key's own part of speech names.
    it "keeps the synsets of two parts of speech that share an offset apart" do
      shared = index_with(["entity%1:03:00:: 00001740 1 11\n",
                           "breathe%2:29:00:: 00001740 1 22\n",
                           "able%3:00:00:: 00001740 1 70\n",
                           "a_cappella%4:02:00:: 00001740 1 0\n"])

      expect(shared.senses("n00001740").map { |sense| sense["key"] }).to eq %w[entity%1:03:00::]
      expect(shared.senses("v00001740").map { |sense| sense["key"] }).to eq %w[breathe%2:29:00::]
      expect(shared.senses("a00001740").map { |sense| sense["key"] }).to eq %w[able%3:00:00::]
      expect(shared.count_of("n00001740")).to eq 11
      expect(shared.count_of("v00001740")).to eq 22
      expect(shared.count_of("a00001740")).to eq 70
      expect(shared.count_of("r00001740")).to be_nil
    end
  end

  # The index spells a lemma its own way: a space becomes an underscore, a hyphen inside a word is
  # written as two, and a character a key cannot hold is written as an escape. A count is found by
  # that spelling, so it is read back before comparing.
  describe "the spelling a sense key uses for a lemma" do
    it "reads a space as an underscore, and a run of hyphens as one" do
      expect(described_class.normalise_lemma("computer mouse")).to eq "computer_mouse"
      expect(described_class.normalise_lemma("3--D")).to eq "3-d"
    end

    it "reads back the escapes a key uses for an apostrophe, a slash and a plus" do
      expect(described_class.normalise_lemma("o-apos-clock")).to eq "o'clock"
      expect(described_class.normalise_lemma("a-sol-b")).to eq "a/b"
      expect(described_class.normalise_lemma("a-plus-b")).to eq "a+b"
    end
  end

  describe "the count of a synset" do
    it "is the count of its one sense" do
      expect(index.count_of("n02330245")).to eq 14
    end

    it "adds the counts of the lemmas that share it" do
      expect(index.count_of("n00458456")).to eq 2
    end

    # The concordance never tagged the fifth sense of "bat", and the index writes no count for it.
    # A count of nothing is not a count of none: it is the difference between a word the corpus
    # never saw and one it saw no times, and only the first is what the files say.
    it "answers no count for a synset never tagged" do
      expect(index.count_of("n02806379")).to be_nil
    end

    it "adds the counts of one lemma of a synset, and no other" do
      expect(index.count_of_lemma("n00458456", "bat")).to eq 1
      expect(index.count_of_lemma("n00458456", "at-bat")).to eq 1
      expect(index.count_of_lemma("n00458456", "dog")).to be_nil
    end
  end

  # The claim the release makes: a count the dictionary records nowhere is answered as no count,
  # never as zero. Princeton's own index writes a zero for a sense the concordance did not tag, so
  # every zero in the fixture is one the reader must not turn into a count of none.
  describe "a count the files do not record" do
    def synsets_in_fixture
      File.foreach(File.join(fixture, "index.sense")).map do |line|
        key, offset, = line.split(" ")
        "#{Words::SenseIndex::LETTER_OF.fetch(Words::SenseIndex.pos_of(key))}#{offset}"
      end.uniq
    end

    it "answers no count, and never zero, for a sense the corpus did not tag" do
      counts = synsets_in_fixture.map { |synset_id| index.count_of(synset_id) }

      expect(counts).not_to include(0)
      expect(counts.compact).to all(be_positive)
      expect(counts.compact.length).to be < counts.length
    end

    # "bat" and "chiropteran" name one synset, and the concordance tagged only "bat": the synset
    # answers the count it has, the untagged lemma answers none, and no sense of either answers zero.
    it "answers no count for one lemma of a synset whose other lemma has one" do
      expect(index.senses("n02139199").map { |sense| sense["count"] }).to eq [2, nil]
      expect(index.count_of("n02139199")).to eq 2
      expect(index.count_of_lemma("n02139199", "chiropteran")).to be_nil
      expect(index.count_of_lemma("n02139199", "bat")).to eq 2
    end
  end

  # Opening a dictionary used to read the whole of index.sense, 7 MB of it, before answering
  # anything: about 1.9 s and 110 MB for a program that only wanted a word's glosses.
  describe "when the index is read" do
    it "reads the sense index the first time a sense is asked for, not when it is opened" do
      dir = Dir.mktmpdir("words-senses")
      (@temporary ||= []) << dir
      File.write(File.join(dir, "index.sense"), "")

      opened = described_class.new(dir)
      File.write(File.join(dir, "index.sense"), "mouse%1:05:00:: 02330245 1 14\n")

      expect(opened.senses("n02330245").map { |sense| sense["key"] }).to eq %w[mouse%1:05:00::]
    end

    it "hands one dictionary's index to every reader of that dictionary" do
      first = described_class.open(fixture)
      second = described_class.open(fixture)

      expect(second).to be(first)
    end

    it "reads a dictionary's index again when the file beside it is rewritten" do
      dir = Dir.mktmpdir("words-senses")
      (@temporary ||= []) << dir
      path = File.join(dir, "index.sense")
      File.write(path, "mouse%1:05:00:: 02330245 1 14\n")
      described_class.open(dir)

      File.write(path, "mouse%1:05:00:: 02330245 1 14\nmouse%1:05:01:: 02330245 1 2\n")

      expect(described_class.open(dir).senses("n02330245").length).to eq 2
    end
  end

  describe "a dictionary that ships no sense index" do
    it "answers no senses and no count rather than guessing" do
      bare = described_class.open(dictionary_without_a_sense_index)

      expect(bare.present?).to be false
      expect(bare.senses("n02330245")).to eq []
      expect(bare.count_of("n02330245")).to be_nil
    end
  end

  describe "the counts carried beside a sense index" do
    # A dictionary of two files, since these are the only two the sense index reads.
    def dictionary(sense_lines, cntlist_lines = nil)
      Dir.mktmpdir("words-senses").tap do |dir|
        File.write(File.join(dir, "index.sense"), sense_lines.join)
        File.write(File.join(dir, "cntlist"), cntlist_lines.join) if cntlist_lines
        (@temporary ||= []) << dir
      end
    end

    # Open English WordNet writes every count as zero in its own index and carries Princeton's counts
    # in a cntlist beside it, so a count of zero in the index is the one a cntlist may fill.
    it "fills in a count its index gives as zero" do
      index = described_class.open(dictionary(["mouse%1:05:00:: 02330245 1 0\n"],
                                              ["14 mouse%1:05:00:: 1\n"]))

      expect(index.senses("n02330245")).to eq [{ "key" => "mouse%1:05:00::", "number" => 1, "count" => 14 }]
    end

    it "keeps the count its index gives, whatever a cntlist says" do
      index = described_class.open(dictionary(["mouse%1:05:00:: 02330245 1 14\n"],
                                              ["99 mouse%1:05:00:: 1\n"]))

      expect(index.count_of("n02330245")).to eq 14
    end

    it "leaves a sense no cntlist names with the count its index gives" do
      index = described_class.open(dictionary(["bat%1:05:00:: 02139199 1 0\n"],
                                              ["14 mouse%1:05:00:: 1\n"]))

      expect(index.count_of("n02139199")).to be_nil
    end

    it "reads nothing from a cntlist that is not there" do
      index = described_class.open(dictionary(["mouse%1:05:00:: 02330245 1 14\n"]))

      expect(index.count_of("n02330245")).to eq 14
    end
  end

  describe "a word's frequency" do
    let(:words) { Words::Wordnet.new(:pure, PaddedDictionary.for_fixture) }

    after { words.close! }

    it "is the tag count of the sense" do
      expect(words.find("mouse").nouns.first.frequency).to eq 14
    end

    # A word's count is the count of its own senses. "mouse" was tagged 14 times; the counts that
    # "black eye", "creep" and "sneak" carry in the synsets it shares with them are theirs, and
    # adding them up was how the gem used to answer 21.
    it "counts the word asked for, and not the other lemmas of its synsets" do
      expect(words.find("mouse").frequency).to eq 14
      expect(words.find("bat").frequency).to eq 3
      expect(words.find("dog").frequency).to eq 44
    end

    it "counts a word once in each part of speech it is used in" do
      expect(words.find("dog").frequency(:noun)).to eq 42
      expect(words.find("dog").frequency(:verb)).to eq 2
    end
  end

  # The table a dictionary's senses are read from is built once and kept beside the lookup index, so
  # a program that opens the same dictionary again reads a copy of the table rather than the whole of
  # index.sense, which is seven megabytes of lines on Princeton WordNet 3.0.
  describe "the copy of the table it keeps" do
    let(:mouse) { [{ "key" => "mouse%1:05:00::", "number" => 1, "count" => 14 }] }

    def dictionary_of_its_own
      Dir.mktmpdir("words-sense-copy").tap do |dir|
        FileUtils.cp_r("#{fixture}/.", dir)
        (@temporary ||= []) << dir
      end
    end

    def with_cache_dir(value = nil)
      original = ENV.fetch("WORDS_CACHE_DIR", nil)
      dir = value || Dir.mktmpdir("words-sense-copy-cache")
      (@temporary ||= []) << dir if value.nil?
      ENV["WORDS_CACHE_DIR"] = dir
      yield dir
    ensure
      ENV["WORDS_CACHE_DIR"] = original
    end

    # A process that opens the dictionary again holds none of the indexes this one has read.
    def starting_again
      described_class.instance_variable_get(:@open).clear
    end

    it "answers a later reader from the copy it kept rather than reading the index again" do
      dir = dictionary_of_its_own

      with_cache_dir do |cache|
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
        copies = Dir.children(cache)
        expect(copies.size).to eq 1
        kept = File.join(cache, copies.first)
        built_at = File.mtime(kept)

        starting_again
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
        expect(File.mtime(kept)).to eq built_at
      end
    end

    # The counts are not always in `index.sense`: the data gem for Open English WordNet 2025 leaves
    # every count at zero there and carries them in the `cntlist` beside it, which the table fills a
    # zero from while it is built. A rebuild that carries new counts across rewrites that file and
    # leaves the index as it was, so a copy checked against the index alone answers the counts it
    # was built with.
    it "builds the table again when the cntlist carrying its counts is rewritten" do
      dir = Dir.mktmpdir("words-sense-cntlist")
      (@temporary ||= []) << dir
      # Sixteen senses: a smaller copy is sampled at no position at all, and so never kept.
      senses = Array.new(16) { |n| "sense#{n}%1:06:00:: #{format('%08d', 23_302_45 + n)} 1 0\n" }
      File.write(File.join(dir, "index.sense"), senses.join)
      list = File.join(dir, "cntlist")
      carried = ->(first) { (0...16).map { |n| "#{n.zero? ? first : n} sense#{n}%1:06:00:: 1\n" }.join }
      File.write(list, carried.call(14))

      with_cache_dir do
        expect(described_class.open(dir).count_of("n02330245")).to eq 14

        # The same lines with another count in the first, given back the time they were written at:
        # the file keeps its size and its time, and the index beside it is untouched, so nothing but
        # the content of the cntlist says the copy is out of date. A check of the two files' sizes and
        # times misses this, and a rebuild can be so quick that the platform's clock cannot tell it
        # from the build before.
        was = File.stat(list)
        File.write(list, carried.call(27))
        File.utime(was.atime, was.mtime, list)

        starting_again
        expect(described_class.open(dir).count_of("n02330245")).to eq 27
      end
    end

    # A copy is named for the files it was built from, and that name is not a guarantee: a file can be
    # replaced by one of the same size at the same moment. The copy is therefore checked against the
    # index that is there before it is used, and one that no longer describes it is built again.
    it "builds the table again when the copy no longer describes the index it was built from" do
      dir = dictionary_of_its_own

      with_cache_dir do |cache|
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
        copies = Dir.children(cache)

        path = File.join(dir, "index.sense")
        stat = File.stat(path)
        File.write(path, "beast%1:05:00:: 02330245 1 3\n".ljust(stat.size))
        File.utime(stat.atime, stat.mtime, path)

        starting_again
        expect(described_class.open(dir).senses("n02330245").map { |sense| sense["key"] })
          .to eq %w[beast%1:05:00::]
        expect(Dir.children(cache)).to eq copies
      end
    end

    # One copy is kept for each dictionary, so a table built again replaces the copy it left rather
    # than adding a second one: a copy named for the files it was built from would be named afresh
    # whenever a file changed, and the copy before it would stay in the cache for good.
    it "keeps one copy for a dictionary whose index has changed, not one for each change" do
      dir = dictionary_of_its_own

      with_cache_dir do |cache|
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
        File.write(File.join(dir, "index.sense"), "beast%1:05:00:: 02330245 1 3\n")

        starting_again
        expect(described_class.open(dir).senses("n02330245").map { |sense| sense["key"] })
          .to eq %w[beast%1:05:00::]
        expect(Dir.children(cache).size).to eq 1
      end
    end

    # A key the index does not hold used to make every process read the whole of `index.sense` to
    # learn whether the index is in key order. The table is built from that file, so it records the
    # order while it is built: a missing key is answered from the copy without reading the lines.
    it "answers a key the index does not hold without reading the lines of the index" do
      dir = Dir.mktmpdir("words-sense-in-order")
      (@temporary ||= []) << dir
      # Sixteen senses, in key order: a smaller copy is sampled at no position at all, and so never
      # kept.
      lines = Array.new(16) do |n|
        "sense#{n}%1:06:00:: #{format('%08d', 23_302_45 + n)} 1 1\n"
      end
      File.write(File.join(dir, "index.sense"), lines.join)

      with_cache_dir do
        expect(described_class.open(dir).sense_of("sense3%1:06:00::")).to eq "n02330248"

        starting_again
        reopened = described_class.open(dir)
        allow(File).to receive(:foreach).and_call_original

        expect(reopened.sense_of("nonexistent%1:06:00::")).to be_nil
        expect(File).not_to have_received(:foreach).with(File.join(dir, "index.sense"))
      end
    end

    # An index out of key order is read through rather than searched, and the order is known from the
    # copy, so a key such an index holds is answered without reading the file again.
    it "answers a key an index out of key order holds, from the copy it kept" do
      dir = Dir.mktmpdir("words-sense-unordered")
      (@temporary ||= []) << dir
      lines = Array.new(16) do |n|
        "sense#{n}%1:06:00:: #{format('%08d', 23_302_45 + n)} 1 1\n"
      end
      File.write(File.join(dir, "index.sense"), lines.reverse.join)

      with_cache_dir do
        expect(described_class.open(dir).sense_of("sense3%1:06:00::")).to eq "n02330248"

        starting_again
        expect(described_class.open(dir).sense_of("sense3%1:06:00::")).to eq "n02330248"
      end
    end

    # The magic says which layout a copy is written in, so a copy from before the order was recorded
    # is built again rather than trusted.
    it "names the layout it writes, so a copy from before it is rebuilt" do
      expect(Words::SenseTable::MAGIC).to eq "words-sense-3\n"
    end

    it "builds the table again when the copy was written before the order was recorded" do
      dir = dictionary_of_its_own

      with_cache_dir do |cache|
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
        kept = File.join(cache, Dir.children(cache).first)
        File.binwrite(kept, File.binread(kept).sub(Words::SenseTable::MAGIC, "words-sense-2\n"))

        starting_again
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
        expect(File.binread(kept)).to start_with(Words::SenseTable::MAGIC)
      end
    end

    # A program that keeps no cache of its own still reads the table, and reads the whole index for it.
    it "answers without keeping a copy when WORDS_CACHE_DIR is empty" do
      dir = dictionary_of_its_own

      with_cache_dir("") do
        expect(described_class.open(dir).senses("n02330245")).to eq mouse
      end
    end

    # A cache is a convenience, and the table's own header says so: a copy that cannot be written costs
    # the next program a rebuild, and nothing more. Two writers in one process used to share the name
    # they wrote under, so the second deleted the first's file and neither kept a copy at all.
    it "keeps a copy when two writers of one process are writing it at once" do
      with_cache_dir do |cache|
        path = File.join(cache, "copy.bin")
        started = Queue.new
        release = Queue.new
        held = Thread.new do
          Words::IndexCache.write_whole(path) do |file|
            started << true
            release.pop
            file.write("first")
          end
        end
        started.pop
        second = Words::IndexCache.write_whole(path) { |file| file.write("second") }
        release << true
        first = held.value

        expect([first, second]).to eq [true, true]
        expect(File.read(path)).to eq "first"
      end
    end
  end
end
