# frozen_string_literal: true

# These read a real WordNet dictionary, so they run only where one is available: set
# WORDS_WORDNET to a directory of WordNet data files, or install the wordnet package.
RSpec.describe "a lookup in a WordNet dictionary", :slow do
  let(:dataset) { RSpec.configuration.wordnet_dataset }
  let(:words) { Words::Wordnet.new(:pure, dataset) }

  before { skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset }

  after { words.close! if dataset }

  it "finds a word the dictionary holds" do
    expect(words.find("mouse")).not_to be_nil
  end

  it "returns nil for a word the dictionary does not hold" do
    expect(words.find("lksdhflasdf;lkjdsfkljsdlkfjsadlkf")).to be_nil
  end
end
