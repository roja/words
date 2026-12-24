# frozen_string_literal: true

# Every verb sense of a whole dictionary, by the frames its line names: the numbers the line writes
# are read for every copy, and each one is a frame WordNet's table of frames holds, numbered from
# one to thirty-five. It is the nightly tier: a whole dictionary's verbs take minutes to walk.
RSpec.describe "the frames of every verb sense", :nightly do
  [
    ["Princeton WordNet 3.0", :wordnet_dataset, "WORDS_WORDNET"],
    ["Open English WordNet 2025", :oewn_dataset, "WORDS_OEWN"],
    ["Open English WordNet 2026", :oewn2026_dataset, "WORDS_OEWN_2026"],
    ["the data gem's copy", :datagem_dataset, "WORDS_DATAGEM"]
  ].each do |name, setting, variable|
    describe "over #{name}" do
      let(:dataset) { RSpec.configuration.public_send(setting) }
      let(:words) { Words::Wordnet.new(:pure, dataset) }

      before do
        skip "no dictionary named by #{variable}" unless dataset
      end

      after { words.close! if dataset }

      it "reads a frame number between one and thirty-five for every verb sense" do
        invalid = []

        words.each_synset(:verb).each do |sense|
          sense.frame_ids.each do |number|
            invalid << [sense.synset_id, number] unless (1..35).cover?(number)
          end
        end

        expect(invalid).to be_empty,
                           "#{invalid.length} frame number(s) outside WordNet's table of frames: " \
                           "#{invalid.first(20).inspect}"
      end
    end
  end
end
