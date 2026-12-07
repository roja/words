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

      # Every lemma the index names, by the senses a lookup of it answers: the reader is asked the
      # same question, with its morphology on, so a word that is an inflection of another answers
      # both. How often a word was tagged is not part of the line, and this tier no longer covers
      # it: one word may be reached through more than one base form, and which count such a word is
      # given is a rule of the dictionary's rather than a reading of its files. Counts are compared
      # by `spec/frequency_lookup_spec.rb`, over the words it records and the senses' own totals,
      # which is a smaller population than the whole lexicon; a count for a word outside it is
      # compared by nothing.
      it "answers every lemma as the reader answers it" do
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
