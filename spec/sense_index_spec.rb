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
      expect(shared.count_of("r00001740")).to eq 0
    end
  end

  describe "the key of one lemma" do
    it "names the sense the lemma has in that synset" do
      expect(index.key_of("n00458456", "bat")).to eq "bat%1:04:00::"
      expect(index.key_of("n00458456", "at-bat")).to eq "at-bat%1:04:00::"
    end

    it "takes a lemma spelled with a space" do
      expect(index.key_of("n02139199", "bat")).to eq "bat%1:05:00::"
      expect(index.key_of("n03793489", "computer mouse")).to eq "computer_mouse%1:06:00::"
    end

    it "answers nil for a word the synset does not hold" do
      expect(index.key_of("n00458456", "dog")).to be_nil
    end
  end

  describe "pairing keys with the lemmas of a synset" do
    it "gives two lemmas spelled alike the two keys that name them" do
      index = index_with(["a%1:10:00:: 06197551 1 0\n", "a%1:10:01:: 06197551 2 0\n"])

      expect(index.keys_for("n06197551", %w[a A])).to eq %w[a%1:10:00:: a%1:10:01::]
    end

    it "gives both lemmas the one key the index names for them" do
      index = index_with(["a%1:10:00:: 06831177 6 0\n"])

      expect(index.keys_for("n06831177", %w[A a])).to eq %w[a%1:10:00:: a%1:10:00::]
    end

    it "reads back the escape a key uses for an apostrophe" do
      index = index_with(["o-apos-clock%4:02:00:: 00198551 1 0\n"])

      expect(index.keys_for("r00198551", ["o'clock"])).to eq ["o-apos-clock%4:02:00::"]
    end

    it "reads back the escape a key uses for a hyphen inside a word" do
      index = index_with(["3--d%1:09:00:: 05325079 2 0\n"])

      expect(index.keys_for("n05325079", ["3-D"])).to eq ["3--d%1:09:00::"]
    end
  end

  describe "the count of a synset" do
    it "is the count of its one sense" do
      expect(index.count_of("n02330245")).to eq 14
    end

    it "adds the counts of the lemmas that share it" do
      expect(index.count_of("n00458456")).to eq 2
    end

    it "is zero for a synset never tagged" do
      expect(index.count_of("n02806379")).to eq 0
    end

    it "adds the counts of one lemma of a synset, and no other" do
      expect(index.count_of_lemma("n00458456", "bat")).to eq 1
      expect(index.count_of_lemma("n00458456", "at-bat")).to eq 1
      expect(index.count_of_lemma("n00458456", "dog")).to be_zero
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
      expect(described_class.open(fixture)).to be(described_class.open(fixture))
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
      expect(bare.count_of("n02330245")).to eq 0
      expect(bare.key_of("n02330245", "mouse")).to be_nil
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

      expect(index.count_of("n02139199")).to eq 0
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
end
