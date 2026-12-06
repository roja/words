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

  it "counts a word as the reference reader counts it" do
    golden["words"].each do |word, count|
      found = words.find(word)

      expect(found).not_to be_nil, "expected #{word.inspect} to be found"
      expect(found.frequency).to eq(count), "frequency of #{word.inspect}"
    end
  end

  # Byte offsets are per data file: at 00001740 the noun is "entity", the verb "breathe", the
  # adjective "able" and the adverb "a cappella", and the four hold counts of their own.
  it "answers a synset with the counts of its own senses alone" do
    expect(words.synset("n00001740").frequency).to eq 11
    expect(words.synset("v00001740").frequency).to eq 25
    expect(words.synset("a00001740").frequency).to eq 70
    expect(words.synset("r00001740").frequency).to be_zero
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

  it "counts every sense of the index once" do
    index = Words::SenseIndex.open(dataset)
    synsets = sense_lines.map { |line| line.split[1] }.uniq
    letters = Words::SenseIndex::POS_LETTERS

    expect(synsets.length).to eq 117_374
    expect(synsets.sum { |offset| letters.sum { |letter| index.count_of("#{letter}#{offset}") } })
      .to eq golden["totals"]["count"]
  end
end
