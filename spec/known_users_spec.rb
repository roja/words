# frozen_string_literal: true

# The calls the three known users of this gem make, copied from their code and run against the
# fixture dictionary. Where a user works something out for itself, such as finding a dictionary
# or choosing a word with both a noun and a verb, the copy does the same against the fixture, so
# the calls themselves are theirs and unchanged.
#
# - MadBomber/experiments, teachable_moment/get_word_definitions.rb
# - programmasaurus/programmasaurus, app/models/wordnet.rb
# - glamrock/hypnoscholar, config/application.rb
RSpec.describe "the calls the known users make" do
  let(:fixture) { PaddedDictionary.for_fixture }

  describe "MadBomber's walk through a word" do
    let(:data) { Words::Wordnet.new(:pure, fixture) }

    after { data.close! }

    it "opens, closes and reopens the connection as the sample does" do
      expect(data.connected?).to be true

      data.close!
      expect(data.connected?).to be false

      data.open!
      expect(data.connected?).to be true

      expect(data.connection_type).to eq :pure
    end

    it "reports the lemma, its parts of speech and its ids" do
      lemma = data.find("mouse")

      expect(lemma.to_s).to eq "mouse, noun/verb"
      expect(lemma.available_pos).to eq %i[noun verb]
      expect(lemma.noun_ids).to eq %w[n02330245 n14289387 n10335563 n03793489]
      expect(lemma.verbs?).to be true
      expect(lemma.nouns.size).to eq 4
      expect(lemma.synsets(:noun).map(&:synset_id)).to eq lemma.noun_ids
    end

    it "reads a sense's gloss, its words and its lexical description" do
      sense = data.find("mouse").nouns.last
      sense2 = data.find("bat").nouns[2]

      expect(sense.gloss).to start_with "a hand-operated electronic device"
      expect(sense2.words).to eq ["squash racket", "squash racquet", "bat"]
      expect(sense2.lexical_description).to eq "nouns denoting man-made objects"
    end

    it "walks a semantic relation to its destination" do
      relation = data.find("mouse").nouns.last.relations.first

      expect(relation.to_s).to eq "Semantic hypernym relation between n03793489 and n03277771"
      expect(relation.is_semantic?).to be true
      expect(relation.source_word).to be_nil
      expect(relation.destination.synset_id).to eq "n03277771"
    end

    it "walks a word-to-word relation in both directions" do
      relation = data.find("mouse").nouns.last.derivationally_related_forms.first

      expect(relation.is_semantic?).to be false
      expect(relation.source_word).to eq "mouse"
      expect(relation.destination_word).to eq "mouse"
      expect(relation.destination.synset_id).to eq "v01212115"
    end

    it "asks every relation the sample asks for by name and by question mark" do
      %w[
        antonyms? entailments? member_of_this_domain_regions? see_alsos?
        attributes? hypernyms? member_of_this_domain_topics? similar_tos?
        causes? hyponyms? member_of_this_domain_usages? substance_holonyms?
        derivationally_related_forms? instance_hypernyms? part_holonyms? substance_meronyms?
        domain_of_synset_regions? instance_hyponyms? part_meronyms? verb_groups?
        domain_of_synset_topics? member_holonyms? participle_of_verbs?
        domain_of_synset_usages? member_meronyms? pertainyms?
      ].each do |question|
        noun = data.find("dog").nouns.first

        expect([true, false]).to include(noun.send(question.to_sym)), question
        expect(noun.send(question.delete("?").to_sym)).to be_an(Array), question
      end
    end

    it "lists the terms a keyword's senses reach, as the sample's loop does" do
      keyword = data.find("bat")
      terms = []
      terms << keyword.nouns.map(&:words) if keyword.nouns?
      terms << keyword.verbs.map(&:words) if keyword.verbs?
      terms = terms.flatten.uniq.sort

      expect(terms).to eq ["at-bat", "bat", "chiropteran", "cricket bat", "squash racket",
                           "squash racquet"]

      keyword.senses.each do |sense|
        next unless sense.hyponyms?
        sense.hyponyms.each do |hyponym|
          expect(hyponym.destination.words).to be_an(Array)
        end
      end
    end

    # The sample guards its use of evocations with this, so what it has to answer is a yes or a no
    # rather than nil or an error; which of the two depends on whether this machine has fetched the
    # release, which is not what the example is about.
    it "answers its evocation guard, so the sample's if-block is still safe to run" do
      expect(data.evocations?).to be(true).or be(false)
    end
  end

  describe "programmasaurus's lookup by synset id" do
    let(:connection) { Words::Wordnet.new(:pure, fixture) }

    after { connection.close! }

    it "builds a synset from the connection's own connector" do
      synset_id = "n02139199"
      synset = Words::Synset.new(synset_id, connection.wordnet_connection, nil)

      expect(synset.synset_id).to eq synset_id
      expect(synset.words).to eq %w[bat chiropteran]
      expect(synset.gloss).to start_with "nocturnal mouselike mammal"
    end

    it "finds a word through the connection it holds" do
      expect(connection.find("bat")).not_to be_nil
    end
  end

  describe "hypnoscholar's first noun among some words" do
    let(:dict) { Words::Wordnet.new(:pure, fixture) }

    after { dict.close! }

    def find_noun(words)
      words.find do |word|
        lemma = dict.find(word)
        lemma && !lemma.nouns.empty?
      end
    end

    it "takes the first word with a noun sense" do
      expect(find_noun(%w[zzzz notaword bat]).to_s).to eq "bat"
    end

    it "finds nothing when none of the words has a noun sense" do
      expect(find_noun(%w[zzzz notaword])).to be_nil
    end

    it "reopens the connection the way its method_missing does" do
      dict.close!
      dict.open!

      expect(dict.connected?).to be true
    end
  end
end
