# frozen_string_literal: true

require "json"

# The correctness claim in the README, checked against an outside reader: NLTK 3.10.4's
# `WordNetCorpusReader` answered each term of the list in `spec/fixtures/golden/agreement-<edition>.json`
# over the same dictionary files, and the comparison is `spec/support/agreement.rb`.
RSpec.describe "the answers, against an outside reader", :slow do
  {
    "princeton-3.0" => %w[wordnet_dataset WORDS_WORDNET],
    "oewn-2025" => %w[oewn_dataset WORDS_OEWN]
  }.each do |edition, (setting, variable)|
    describe "on #{edition}" do
      let(:dataset) { RSpec.configuration.public_send(setting) }
      let(:golden) do
        JSON.parse(File.read(File.expand_path("fixtures/golden/agreement-#{edition}.json", __dir__)))
      end

      before do
        skip "no #{edition} dictionary: set #{variable} to a directory of data files" unless dataset
      end

      # Every term at once, so that one run says how far apart the two readers are rather than only
      # that one term is: the report names each disagreement and the attributes it is in.
      it "answers every term of the list as the reader answers it" do
        words = Words::Wordnet.new(:pure, dataset)
        disagreements = Agreement.disagreements(words, golden)

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} of #{golden['terms'].length} terms disagree with " \
                                 "#{golden['reader']} on #{golden['edition']}:\n#{disagreements.join("\n")}"
      ensure
        words&.close!
      end

      it "reads the edition the golden was recorded from" do
        words = Words::Wordnet.new(:pure, dataset)
        expect(words.wordnet_connection.edition).to be(Agreement::EDITION_NAMES.fetch(golden["edition"]))
      ensure
        words&.close!
      end
    end
  end
end
