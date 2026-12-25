# frozen_string_literal: true

# A walk of the whole dictionary: every synset of a part of speech, read a line at a time from its
# data file, and every lemma its index writes, in the order the files hold them. The counts are
# NLTK 3.10.4's `len(list(all_synsets(pos)))` and `len(all_lemma_names(pos))`, with the underscores
# of a compound lemma read as spaces.
RSpec.describe "a walk of the lexicon" do
  describe "over the fixture dictionary" do
    let(:fixture) { PaddedDictionary.for_fixture }
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    after { words.close! }

    it "walks every synset of each part of speech, and all of them in turn" do
      expect(%i[noun verb adjective adverb].map { |pos| words.each_synset(pos).count })
        .to eq [93, 9, 10, 3]
      expect(words.each_synset.count).to eq 115
    end

    it "starts the nouns at the root, in the order the data file writes them" do
      expect(words.each_synset(:noun).first.synset_id).to eq "n00001740"
    end

    it "yields a synset per entry line, each reading its own line" do
      walked = words.each_synset(:verb).to_a

      expect(walked).to all(be_a(Words::Synset))
      walked.each { |synset| expect(words.synset(synset.synset_id).gloss).to eq synset.gloss }
    end

    it "includes a satellite adjective with the adjectives, under the id its head answers" do
      walked = words.each_synset(:adjective).to_a

      expect(walked.map(&:synset_id)).to include("a00014358", "a00020103")
      expect(walked.map(&:synset_id)).to all(match(/\Aa\d{8}\z/))
    end

    it "walks every lemma of each part of speech, in the order the index file writes them" do
      expect(words.each_lemma(:noun).to_a).to eq %w[animal bat dog mouse]
      expect(words.each_lemma(:verb).to_a).to eq %w[dog mouse]
      expect(words.each_lemma(:adverb).to_a).to eq %w[quickly]
      expect(words.each_lemma(:adjective).to_a).to eq %w[a.m. abounding batty d.o.a. outback abundant
                                                         antemeridian dead inaccessible insane]
    end

    it "walks each lemma once, at its first appearance in the order of the parts of speech" do
      walked = words.each_lemma.to_a

      expect(walked.count).to eq 15
      expect(walked.count("dog")).to eq 1
      expect(walked.count("mouse")).to eq 1
      expect(walked.first).to eq "animal"
    end

    it "answers an Enumerator without a block, which builds a synset only as one is asked for" do
      walk = words.each_synset(:noun)

      expect(walk).to be_a(Enumerator)
      expect(words.each_lemma).to be_a(Enumerator)

      built = 0
      allow(Words::Synset).to receive(:new).and_wrap_original do |original, *args|
        built += 1
        original.call(*args)
      end
      expect(walk.first(2).size).to eq 2
      expect(built).to eq 2
    end

    it "refuses a part of speech it has no file for, naming the four it walks" do
      expect { words.each_synset(:pronoun) }.to raise_error(ArgumentError, /:noun.*:verb.*:adjective.*:adverb/)
      expect { words.each_lemma(:pronoun) }.to raise_error(ArgumentError, /:noun.*:verb.*:adjective.*:adverb/)
    end

    it "refuses a walk of a closed dictionary" do
      words.close!

      expect { words.each_synset(:noun) }.to raise_error(Words::NoWordnetConnection)
      expect { words.each_lemma(:noun) }.to raise_error(Words::NoWordnetConnection)
    end
  end

  # The counts NLTK 3.10.4 answers over each edition, by part of speech and in all.
  counts = {
    "princeton-3.0" => { synsets: [82_115, 13_767, 18_156, 3_621, 117_659],
                         lemmas: [117_798, 11_529, 21_479, 4_481, 147_306] },
    "oewn-2025" => { synsets: [71_864, 13_821, 18_219, 3_615, 107_519],
                     lemmas: [97_618, 11_604, 21_575, 4_485, 127_311] },
    "oewn-2026" => { synsets: [71_880, 13_822, 18_218, 3_615, 107_535],
                     lemmas: [97_659, 11_612, 21_581, 4_486, 127_365] }
  }

  [
    ["Princeton WordNet 3.0", "princeton-3.0", :wordnet_dataset, "WORDS_WORDNET", :princeton_30],
    ["Open English WordNet 2025", "oewn-2025", :oewn_dataset, "WORDS_OEWN", :oewn_2025],
    ["Open English WordNet 2026", "oewn-2026", :oewn2026_dataset, "WORDS_OEWN_2026", :oewn_2026]
  ].each do |name, edition, setting, variable, symbol|
    describe "over #{name}", :nightly do
      let(:dataset) { RSpec.configuration.public_send(setting) }
      let(:words) { Words::Wordnet.new(:pure, dataset) }

      before do
        skip "no #{name} dictionary: set #{variable} to a directory of data files" unless dataset
        skip "this dictionary is not #{name}" unless words.wordnet_connection.edition == symbol
      end

      after { words.close! if dataset }

      it "walks the synsets of each part of speech, and all of them" do
        expect(%i[noun verb adjective adverb].map { |pos| words.each_synset(pos).count })
          .to eq counts.fetch(edition).fetch(:synsets).first(4)
        expect(words.each_synset.count).to eq counts.fetch(edition).fetch(:synsets).last
      end

      it "walks the lemmas of each part of speech, and all of them once each" do
        expect(%i[noun verb adjective adverb].map { |pos| words.each_lemma(pos).count })
          .to eq counts.fetch(edition).fetch(:lemmas).first(4)
        expect(words.each_lemma.to_a.uniq.size).to eq counts.fetch(edition).fetch(:lemmas).last
      end
    end
  end

  # The data gem's copy is a copy of one release of the edition, and answers its counts: the counts
  # the table holds for that edition are compared, whichever the gem's version names it as.
  describe "over the data gem's copy", :nightly do
    let(:dataset) { RSpec.configuration.datagem_dataset }
    let(:words) { Words::Wordnet.new(:pure, dataset) }
    let(:edition) { { oewn_2025: "oewn-2025", oewn_2026: "oewn-2026" }[words.wordnet_connection.edition] }

    before do
      skip "no data gem dictionary: set WORDS_DATAGEM to a directory of data files" unless dataset
      skip "the data gem's copy is not Open English WordNet" if edition.nil?
    end

    after { words.close! if dataset }

    it "walks the synsets of each part of speech, and all of them" do
      expect(%i[noun verb adjective adverb].map { |pos| words.each_synset(pos).count })
        .to eq counts.fetch(edition).fetch(:synsets).first(4)
      expect(words.each_synset.count).to eq counts.fetch(edition).fetch(:synsets).last
    end

    it "walks the lemmas of each part of speech, and all of them once each" do
      expect(%i[noun verb adjective adverb].map { |pos| words.each_lemma(pos).count })
        .to eq counts.fetch(edition).fetch(:lemmas).first(4)
      expect(words.each_lemma.to_a.uniq.size).to eq counts.fetch(edition).fetch(:lemmas).last
    end
  end
end
