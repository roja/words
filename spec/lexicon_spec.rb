# frozen_string_literal: true

require "json"

# The whole lexicon, against an outside reader: every sense of the dictionary and every lemma its
# index names, compared with what NLTK 3.10.4's `WordNetCorpusReader` answered over the same files.
# The reader's answers are recorded as a digest of each block of them (`spec/support/lexicon.rb`,
# and `spec/support/record_lexicon.py` to record them again), so a disagreement names the block and
# the senses it is in rather than only that something differs.
#
# It is the nightly tier: a hundred thousand senses and a hundred and fifty thousand lemmas take
# minutes, and a dictionary changes only when the edition does.
RSpec.describe "the whole lexicon, against an outside reader", :nightly do
  {
    "princeton-3.0" => %w[wordnet_dataset WORDS_WORDNET],
    "oewn-2025" => %w[oewn_dataset WORDS_OEWN]
  }.each do |edition, (setting, variable)|
    describe "on #{edition}" do
      let(:dataset) { RSpec.configuration.public_send(setting) }
      let(:recorded) do
        JSON.parse(File.read(File.expand_path("fixtures/golden/lexicon-#{edition}.json", __dir__)))
      end

      before do
        skip "no #{edition} dictionary: set #{variable} to a directory of data files" unless dataset
      end

      it "answers every sense as the reader answers it" do
        words = Words::Wordnet.new(:pure, dataset)
        lines = Lexicon.synset_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded.fetch("synsets"), lines, label: "sense")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['synsets']['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end

      it "answers every lemma, and its frequency, as the reader answers them" do
        words = Words::Wordnet.new(:pure, dataset)
        lines = Lexicon.lemma_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded.fetch("lemmas"), lines, label: "lemma")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['lemmas']['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end
    end
  end
end
