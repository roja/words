# frozen_string_literal: true

require "json"

# These read a real WordNet dictionary, so they run only where one is available: set
# WORDS_WORDNET to a directory of Princeton WordNet 3.0 data files, or WORDS_OEWN to a
# directory of Open English WordNet data files, or install the wordnet package.
RSpec.describe "a lookup in a WordNet dictionary", :slow do
  def letter(pos)
    { noun: "n", verb: "v", adjective: "a", adverb: "r" }[pos]
  end

  def tagsense_counts(homographs)
    homographs.tagsense_counts.flat_map(&:to_a).map { |pos, count| "#{letter(pos)}#{count}" }.join("|")
  end

  describe "in Princeton WordNet 3.0" do
    let(:dataset) { RSpec.configuration.wordnet_dataset }
    let(:words) { Words::Wordnet.new(:pure, dataset) }
    let(:golden) { JSON.parse(File.read(File.expand_path("fixtures/golden/princeton-3.0-lookups.json", __dir__))) }

    before do
      skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
      skip "this dictionary is not Princeton WordNet 3.0" unless words.wordnet_connection.edition == :princeton_30
    end

    after { words.close! if dataset }

    it "finds a word the dictionary holds" do
      expect(words.find("mouse")).not_to be_nil
    end

    # "Never nil for a word a dictionary holds", sampled rather than taken on trust: every ninety
    # seventh lemma of the four index files, about 1,200 words spread over the whole alphabet, each
    # of which the dictionary's own index says it holds.
    it "finds every sample it takes of the lemmas the index files hold" do
      lemmas = %w[noun verb adj adv].flat_map do |pos|
        File.readlines(File.join(dataset, "index.#{pos}"), mode: "rb:UTF-8")
            .filter_map { |line| line[/\A[^\s]/] && line.split.first }
      end
      sample = lemmas.each_slice(97).map(&:first)

      expect(sample.length).to be > 1_000
      expect(sample.reject { |lemma| words.find(lemma) }).to be_empty
    end

    # A caller types a word, and the keyboard offers more than one way to type the same word: a
    # space either side of it, two between its words, a tab where a space goes, or an underscore
    # where the index writes one. All of them are the word the dictionary holds.
    it "reads a word however the space around and inside it was typed" do
      [" mouse", "mouse ", "\tmouse", "MOUSE", "mouse\n", "mouse"].each do |typed|
        expect(words.find(typed)&.lemma).to eq("mouse"), "#{typed.inspect} was not read as mouse"
      end
      ["new  york", "new_york", "  new york ", "New York"].each do |typed|
        expect(words.find(typed)&.lemma).to eq("new york"), "#{typed.inspect} was not read as new york"
      end
    end

    it "returns nil for a word the dictionary does not hold" do
      expect(words.find("lksdhflasdf;lkjdsfkljsdlkfjsadlkf")).to be_nil
    end

    it "answers every recorded lookup as the gem answered it before the index was built" do
      golden["lookups"].each do |term, expected|
        found = words.find(term)
        if expected.nil?
          expect(found).to be_nil, "expected #{term.inspect} to be unknown in Princeton WordNet 3.0"
          next
        end

        expect(found).not_to be_nil, "expected #{term.inspect} to be found"
        expect(found.lemma).to eq(expected["lemma"]), "lemma for #{term.inspect}"
        expect(tagsense_counts(found)).to eq(expected["tagsense_counts"]), "tag sense counts for #{term.inspect}"
        expect(found.synset_ids).to eq(expected["synset_ids"]), "synset ids for #{term.inspect}"
      end
    end

    it "names a sense by its key, and counts how often it was tagged" do
      mouse = words.find("mouse").nouns.first

      expect(mouse.sense_keys).to eq ["mouse%1:05:00::"]
      expect(mouse.sense_key("mouse")).to eq "mouse%1:05:00::"
      expect(mouse.frequency).to eq 14
    end

    it "reaches a base form the rules of detachment make" do
      expect(words.find("animals").lemma).to eq "animal"
      expect(words.lemmatize("animals")).to eq "animal"
    end

    # The exception lists are a separate part of the distribution: the archive that holds only
    # the data and index files has none, and then only the rules can answer.
    it "reaches a base form only an exception list names, where the dictionary ships one" do
      skip "this dictionary ships no exception lists" unless File.exist?(File.join(dataset, "noun.exc"))

      expect(words.find("mice").lemma).to eq "mouse"
      expect(words.find("geese").lemma).to eq "goose"
      expect(words.lemmatize("mice")).to eq "mouse"
      expect(words.find("ran").available_pos).to eq [:verb]
    end

    it "reaches the terms the table of two characters could not" do
      golden["missed"].each do |term, expected|
        found = words.find(term)

        expect(found).not_to be_nil, "expected #{term.inspect} to be found"
        expect(found.lemma).to eq(expected["lemma"]), "lemma for #{term.inspect}"
        expect(tagsense_counts(found)).to eq(expected["tagsense_counts"]), "tag sense counts for #{term.inspect}"
        expect(found.synset_ids).to eq(expected["synset_ids"]), "synset ids for #{term.inspect}"
      end
    end

    it "reads the synsets its lookups name" do
      golden["synsets"].each do |synset_id, expected|
        synset = words.find(expected["lemma"]).synsets.find { |candidate| candidate.synset_id == synset_id }

        expect(synset).not_to be_nil, "expected #{synset_id} among the senses of #{expected['lemma'].inspect}"
        expect(synset.words).to eq(expected["words"]), "words of #{synset_id}"
        expect(synset.gloss).to eq(expected["gloss"]), "gloss of #{synset_id}"
        expect(synset.lexical_filenum).to eq(expected["lexical_filenum"]), "lexical file of #{synset_id}"
        expect(synset.lexical_category.to_s).to eq(expected["lexical_catagory"]), "lexical category of #{synset_id}"
        expect(synset.relations.size).to eq(expected["relation_count"]), "relations of #{synset_id}"
        expect(synset.relations(:hypernym).map { |relation| relation.destination.synset_id })
          .to eq(expected["hypernyms"]), "hypernyms of #{synset_id}"
      end
    end
  end

  describe "in Open English WordNet" do
    let(:dataset) { RSpec.configuration.oewn_dataset }
    let(:words) { Words::Wordnet.new(:pure, dataset) }

    before { skip "no Open English WordNet: set WORDS_OEWN to a directory of data files" unless dataset }

    after { words.close! if dataset }

    it "reports the edition it read" do
      expect(words.wordnet_connection.edition).to be :oewn_2025
    end

    it "finds the senses of a word the edition holds" do
      found = words.find("bat")

      expect(found).not_to be_nil
      expect(found.synset_ids).to eq(%w[
                                       n01735275 n00457458 n03665363 n02508570 n02186102
                                       v01462895 v00008303 v01463283 v01463158 v01462634
                                     ])
    end

    it "names a sense by its key, and counts nothing where the edition holds no counts" do
      mouse = words.find("mouse").nouns.first

      expect(mouse.sense_keys).to eq ["mouse%1:05:00::"]
      expect(mouse.frequency).to be_zero
    end

    it "reaches a base form, through the rules and through the exception lists" do
      expect(words.find("animals").lemma).to eq "animal"
      expect(words.find("mice").lemma).to eq "mouse"
      expect(words.lemmatize("children")).to eq "child"
    end

    it "reads a synset through the offsets its own index files give" do
      synset = words.find("bat").synsets.first

      expect(synset.synset_id).to eq("n01735275")
      expect(synset.words).to eq(%w[bat chiropteran])
      expect(synset.gloss).to start_with("nocturnal mouselike mammal")
      expect(synset.relations(:hypernym).map { |relation| relation.destination.synset_id }).to eq(%w[n01581434])
    end

    # This edition holds lemmas whose letters are not ASCII, and its index files are read as
    # characters rather than as bytes so that they can be found.
    it "finds a lemma whose letters are not ASCII" do
      %w[arlêng provençal señor señora señorita].each do |term|
        found = words.find(term)

        expect(found).not_to be_nil, "expected #{term.inspect} to be found"
        expect(found.lemma).to eq term
      end
    end
  end
end
