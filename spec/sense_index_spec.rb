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
    def index_with(lines)
      dir = Dir.mktmpdir("words-sense-lines")
      (@temporary ||= []) << dir
      File.write(File.join(dir, "index.sense"), lines.join)
      described_class.open(dir)
    end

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

  describe "a word's frequency" do
    let(:words) { Words::Wordnet.new(:pure, PaddedDictionary.for_fixture) }

    after { words.close! }

    it "is the tag count of the sense" do
      expect(words.find("mouse").nouns.first.frequency).to eq 14
    end

    it "adds the counts of every sense of the word" do
      expect(words.find("bat").frequency).to eq words.find("bat").synsets.sum(&:frequency)
    end
  end
end
