# frozen_string_literal: true

require "json"

# The lemmas and sense keys of the whole dictionary, not a word list: each synset's words are
# compared with the line of the data file that holds it, and its keys with the sense index. These
# read a real dictionary, so they run only where one is available: set WORDS_WORDNET to a
# directory of Princeton WordNet 3.0 data files, or install the wordnet package.
RSpec.describe "the lemmas and sense keys of the whole dictionary", :slow do
  let(:dataset) { RSpec.configuration.wordnet_dataset }
  let(:words) { Words::Wordnet.new(:pure, dataset) }
  let(:golden) { JSON.parse(File.read(File.expand_path("fixtures/golden/lemmas-3.0.json", __dir__))) }

  before do
    skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
    skip "this dictionary is not Princeton WordNet 3.0" unless words.wordnet_connection.edition == :princeton_30
  end

  after { words.close! if dataset }

  # Every synset of the four data files, as the id its line begins at and the line itself.
  def each_synset
    { "n" => "noun", "v" => "verb", "a" => "adj", "r" => "adv" }.each do |letter, pos|
      path = File.join(dataset, "data.#{pos}")
      next unless File.exist?(path)

      File.readlines(path, chomp: true).each do |line|
        next unless line.match?(/\A\d{8} /)

        yield "#{letter}#{line[0, 8]}", line
      end
    end
  end

  # The lemmas a data line writes, and the marker each holds, read here rather than by the gem:
  # a line is <offset> <lexical file> <type> <count>, then a lemma and its lexical id for each
  # one, and a lemma may hold a dot or a marker of its own.
  def lemmas_of(line)
    fields = line.split(" | ").first.split(" ")
    count = fields[3].to_i(16)
    fields.drop(4).each_slice(2).first(count).map do |lemma, lexical_id|
      word, marker = lemma.match(/\A(.*?)\((a|p|ip)\)\z/)&.captures || [lemma, nil]
      { word: word.tr("_", " "), marker: marker, lexical_id: lexical_id }
    end
  end

  it "reads every synset's lemmas as its line writes them, and names its senses" do
    wrong_words = []
    wrong_keys = []

    each_synset do |synset_id, line|
      synset = words.synset(synset_id)
      expected = lemmas_of(line)
      actual = synset.words_with_lexical_ids

      unless actual.map { |entry| [entry[:word], entry[:marker], entry[:lexical_id]] } ==
             expected.map { |entry| [entry[:word], entry[:marker], entry[:lexical_id]] }
        wrong_words << [synset_id, actual.map { |entry| entry[:word] }, expected.map { |entry| entry[:word] }]
      end

      named = synset.sense_keys.map { |key| Words::SenseIndex.normalise_lemma(Words::SenseIndex.lemma_of(key)) }
      held = synset.words.map { |word| Words::SenseIndex.normalise_lemma(word) }
      wrong_keys << [synset_id, synset.words] unless (named - held).empty?
    end

    expect(wrong_words.first(5)).to be_empty
    expect(wrong_words.length).to eq 0
    expect(wrong_keys.first(5)).to be_empty
    expect(wrong_keys.length).to eq 0
  end

  it "reads the lemmas and keys a dot or a marker complicates, as the reference reader does" do
    golden["synsets"].each do |synset_id, expected|
      synset = words.synset(synset_id)

      expect(synset).not_to be_nil, "expected #{synset_id} to be found"
      expect(synset.words).to eq(expected["words"]), "words of #{synset_id}"
      expect(synset.sense_keys).to eq(expected["sense_keys"]), "sense keys of #{synset_id}"
    end
  end
end
