# frozen_string_literal: true

require "json"

# How often a word was tagged, against the answers the Natural Language Toolkit's WordNet reader
# gives over the same files, and over the whole sense index rather than a word list. These read a
# real dictionary, so they run only where one is available: set WORDS_WORDNET to a directory of
# Princeton WordNet 3.0 data files, or install the wordnet package.
RSpec.describe "a word's frequency, and the senses it is made of", :slow do
  let(:dataset) { RSpec.configuration.wordnet_dataset }
  let(:words) { Words::Wordnet.new(:pure, dataset) }
  let(:golden) { JSON.parse(File.read(File.expand_path("fixtures/golden/frequencies-3.0.json", __dir__))) }

  before do
    skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
    skip "this dictionary is not Princeton WordNet 3.0" unless words.wordnet_connection.edition == :princeton_30
  end

  after { words.close! if dataset }

  def sense_lines
    File.readlines(File.join(dataset, "index.sense"), chomp: true).reject { |line| line.strip.empty? }
  end

  # The reference reader counts a sense the concordance never tagged as nothing, and its zero is
  # this gem's nil: a word it counted no times is one no count was recorded for.
  it "counts a word as the reference reader counts it" do
    golden["words"].each do |word, count|
      found = words.find(word)

      expect(found).not_to be_nil, "expected #{word.inspect} to be found"
      expect(found.frequency).to eq(count.zero? ? nil : count), "frequency of #{word.inspect}"
    end
  end

  # Byte offsets are per data file: at 00001740 the noun is "entity", the verb "breathe", the
  # adjective "able" and the adverb "a cappella", and the first three hold counts of their own. The
  # adverb's sense was never tagged, and answers no count rather than one of zero.
  it "answers a synset with the counts of its own senses alone" do
    expect(words.synset("n00001740").frequency).to eq 11
    expect(words.synset("v00001740").frequency).to eq 25
    expect(words.synset("a00001740").frequency).to eq 70
    expect(words.synset("r00001740").frequency).to be_nil
  end

  it "answers every sense of the index under the synset its key names" do
    index = Words::SenseIndex.open(dataset)
    lines = sense_lines
    missing = lines.reject do |line|
      key, offset, = line.split
      index.senses("#{Words::SenseIndex.pos_of(key)}#{offset}").any? { |sense| sense["key"] == key }
    end

    expect(lines.length).to eq golden["totals"]["senses"]
    expect(missing.first(10)).to be_empty
    expect(missing.length).to eq 0
  end

  # Which file the count comes from: the index carries every sense with the count the build gave
  # it, and the count list carries the senses that were tagged, writing an adjective's key with the
  # marker the data file puts after its lemma, `preceding(a)` where the index writes `preceding`.
  # Read by raw key the two spellings name different senses in 130 places, and a reader that sums
  # the count list alone answers nothing for those senses. The number here is the index's: it is
  # the file the dictionary names its senses in, it holds every sense rather than the tagged ones,
  # and it is the only one of the two that the second edition ships.
  it "counts a sense the count list spells with a marker" do
    expect(words.synset("a00126116").frequency).to eq 1
    expect(words.find("above-mentioned").frequency).to eq 1
    expect(words.find("above").frequency).to eq 54
  end

  it "counts every sense of the index once" do
    index = Words::SenseIndex.open(dataset)
    synsets = sense_lines.map { |line| line.split[1] }.uniq
    letters = Words::SenseIndex::POS_LETTERS

    expect(synsets.length).to eq 117_374
    expect(synsets.sum { |offset| letters.filter_map { |letter| index.count_of("#{letter}#{offset}") }.sum })
      .to eq golden["totals"]["count"]
  end
end
