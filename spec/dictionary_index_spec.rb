# frozen_string_literal: true

require "fileutils"
require "json"
require "tmpdir"

RSpec.describe Words::DictionaryIndex do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }
  let(:cache_dir) { Dir.mktmpdir("words-cache") }
  let(:temporary) { [] }

  after do
    FileUtils.remove_entry(cache_dir)
    temporary.each { |dir| FileUtils.remove_entry(dir) }
  end

  def open_index(directory = fixture, cache: cache_dir)
    described_class.open(directory, cache_dir: cache)
  end

  def temporary_dir
    Dir.mktmpdir("words-spec").tap { |dir| temporary << dir }
  end

  # A copy of the fixture dictionary carrying the index lines given, sorted by lemma.
  def dictionary_in(dir, extra: {})
    %w[data.noun data.verb data.adj data.adv index.verb index.adj index.adv].each do |name|
      FileUtils.cp(File.join(fixture, name), File.join(dir, name))
    end
    notice, body = File.readlines(File.join(fixture, "index.noun")).partition { |line| line =~ /\A\s+\d+ / }
    File.write(File.join(dir, "index.noun"), (notice + sorted(body, extra)).join)
    dir
  end

  def sorted(body, extra)
    (body + Array(extra["noun"])).sort_by { |line| line[/\A\S+/] }
  end

  it "recognises the edition of the dictionary it opened" do
    expect(open_index.edition).to be :princeton_30
  end

  # The README says both Princeton editions are read. WordNet 3.1 ships the same files under its own
  # notice, so a dictionary carrying that notice is recognised rather than refused, and the entries
  # are read from it the same way: CI fetches 3.0, and this is where 3.1 is answered.
  it "reads a dictionary whose notice is Princeton WordNet 3.1's" do
    dir = Dir.mktmpdir("words-31")
    FileUtils.cp_r("#{fixture}/.", dir)
    path = File.join(dir, "index.noun")
    File.write(path, File.read(path).sub("WordNet 3.0 Copyright", "WordNet 3.1 Copyright"))

    index = described_class.open(dir, cache_dir: nil)

    expect(index.edition).to be :princeton_31
    expect(index.homographs("mouse")["synset_ids"]).to include "n03793489"
  ensure
    FileUtils.remove_entry(dir) if dir && File.directory?(dir)
  end

  describe "a lookup" do
    it "returns the senses the index files hold" do
      expect(open_index.homographs("bat")).to eq(
        "lemma" => "bat",
        "tagsense_counts" => "n2",
        "synset_ids" => "n02139199|n00458456|n04292414|n03132076|n02806379"
      )
    end

    it "cleans the term the way the index files spell it" do
      expect(open_index.homographs("Bat")).to eq(open_index.homographs("bat"))
    end

    it "returns nil for a term the dictionary does not hold" do
      expect(open_index.homographs("notaword")).to be_nil
    end

    it "returns nil for an empty term" do
      expect(open_index.homographs("")).to be_nil
    end

    it "reaches a lemma of one character, which a table of two characters cannot" do
      dictionary = dictionary_in(temporary_dir,
                                 extra: { "noun" => ["i n 3 4 @ ~ #m #s 3 0 14641397 13742573 06832033\n"] })

      expect(open_index(dictionary).homographs("i")).to eq(
        "lemma" => "i",
        "tagsense_counts" => "n0",
        "synset_ids" => "n14641397|n13742573|n06832033"
      )
    end

    # Open English WordNet holds lemmas whose letters lie outside ASCII, and a reader that compares
    # the bytes of a line with the characters of a term never matches one of them.
    it "reaches a lemma whose letters are not ASCII" do
      dictionary = dictionary_in(temporary_dir,
                                 extra: { "noun" => ["señor n 1 1 @ 1 0 00015388\n",
                                                     "señora n 1 1 @ 1 0 00015388\n"] })
      index = open_index(dictionary)

      expect(index.homographs("señor")).to eq(
        "lemma" => "señor",
        "tagsense_counts" => "n0",
        "synset_ids" => "n00015388"
      )
      expect(index.homographs("SEÑORA")).to eq(index.homographs("señora"))
    end
  end

  describe "the cache" do
    it "is written on the first open and read on the next" do
      built = open_index
      expect(built.from_cache?).to be false
      expect(File.exist?(built.cache_path)).to be true

      loaded = open_index
      expect(loaded.from_cache?).to be true
      expect(loaded.fingerprint).to eq built.fingerprint
      expect(loaded.homographs("bat")).to eq built.homographs("bat")
    end

    it "is rebuilt when the dictionary changes" do
      first = open_index
      changed = dictionary_in(temporary_dir, extra: { "noun" => ["vonnegut n 1 1 @ 1 0 10638688\n"] })
      rebuilt = open_index(changed)

      expect(rebuilt.fingerprint).not_to eq first.fingerprint
      expect(rebuilt.from_cache?).to be false
    end

    it "is ignored when it does not fit the dictionary it is named for" do
      index = open_index
      stale = { "format" => Words::IndexCache::FORMAT, "prefixes" => { "noun" => { "ba" => 0 } } }
      File.write(index.cache_path, JSON.generate(stale))

      expect(open_index.from_cache?).to be false
      expect(open_index.homographs("bat")).not_to be_nil
    end

    it "is left out when it cannot be written" do
      skip "no permission bits on Windows" if Gem.win_platform?

      locked = temporary_dir
      File.chmod(0o500, locked)

      expect(open_index(cache: File.join(locked, "words")).homographs("bat")).not_to be_nil
    end
  end

  describe "a dictionary it cannot read" do
    it "refuses one that holds no index files, naming the directory and the editions" do
      bare = temporary_dir
      FileUtils.cp(File.join(fixture, "data.noun"), bare)

      expect { open_index(bare) }.to raise_error(Words::BadWordnetDataset) { |error|
        expect(error.message).to include(bare, "Open English WordNet", "Princeton WordNet 3.0")
      }
    end

    it "refuses one whose notice it does not know, naming the directory and the editions" do
      other = temporary_dir
      FileUtils.cp_r("#{fixture}/.", other)
      File.write(File.join(other, "index.noun"),
                 "  1 Some other dictionary, all rights reserved.\n" \
                 "bat n 5 6 @ ~ #m %p + ; 5 2 02139199 00458456 04292414 03132076 02806379\n")

      expect { open_index(other) }.to raise_error(Words::BadWordnetDataset) { |error|
        expect(error.message).to include(other, "Open English WordNet", "Princeton WordNet 3.0")
      }
    end
  end
end
