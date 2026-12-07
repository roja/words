# frozen_string_literal: true

require "json"

# The inflections a lookup must reach, and the senses each one reaches, against the answers the
# Natural Language Toolkit's WordNet reader gives over the same Princeton WordNet 3.0 files.
# These read a real dictionary, so they run only where one is available: set WORDS_WORDNET to a
# directory of Princeton WordNet 3.0 data files, or install the wordnet package.
RSpec.describe "an inflected form, answered as the reference reader answers it", :slow do
  let(:dataset) { RSpec.configuration.wordnet_dataset }
  let(:words) { Words::Wordnet.new(:pure, dataset) }
  let(:golden) { JSON.parse(File.read(File.expand_path("fixtures/golden/morphology-3.0.json", __dir__))) }

  before do
    skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
    skip "this dictionary is not Princeton WordNet 3.0" unless words.wordnet_connection.edition == :princeton_30
    skip "this dictionary ships no exception lists" unless File.exist?(File.join(dataset, "noun.exc"))
  end

  after { words.close! if dataset }

  it "reaches every sense of every part of speech the form inflects" do
    golden["terms"].each do |term, expected|
      found = words.find(term)

      expect(found).not_to be_nil, "expected #{term.inspect} to be found"
      expect(found.synset_ids).to eq(expected["synset_ids"]), "synset ids for #{term.inspect}"
    end
  end

  it "answers the base form the order Wordnet#lemmatize documents reaches" do
    golden["terms"].each do |term, expected|
      expect(words.lemmatize(term)).to eq(expected["lemmatize"]), "lemma for #{term.inspect}"
    end
  end

  it "names each part of speech it answers in" do
    letters = { "n" => :noun, "v" => :verb, "a" => :adjective, "r" => :adverb }

    golden["terms"].each do |term, expected|
      wanted = expected["synset_ids"].map { |synset_id| letters[synset_id[0]] }.uniq

      expect(words.find(term).available_pos).to eq(wanted), "parts of speech of #{term.inspect}"
    end
  end

  it "answers each part of speech of a word with its own base form" do
    was = words.find("was")

    expect(was.nouns.map(&:lemma).uniq).to eq ["wa"]
    expect(was.verbs.map(&:lemma).uniq).to eq ["be"]
  end

  # The dictionary records no rule by which the inflection of a phrase sits on its first word, so
  # a collocation is answered where the edition's own files list it and left unanswered where they
  # do not: the noun exception list names "runners-up runner-up", while "attorneys general" is in
  # neither an index nor a list of these files.
  it "answers a collocation the dictionary's files list, and none they do not" do
    runners_up = words.find("runners-up")

    expect(runners_up.lemma).to eq "runner-up"
    expect(runners_up.synset_ids).to eq words.find("runner-up").synset_ids
    expect(words.find("boxfuls").lemma).to eq "boxful"

    expect(words.find("attorneys general")).to be_nil
    expect(words.find("courts-martial")).to be_nil
    expect(words.find("ran away")).to be_nil
    expect(words.find("boxesful")).to be_nil
  end
end
