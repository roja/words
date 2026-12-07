# frozen_string_literal: true

require_relative "../words-data-oewn/lib/words/data/oewn/counts"

# The counts the data gem carries into Open English WordNet, measured on the two editions themselves.
#
# The figures are the ones on the data gem's issue, with no tolerance: a count that moves is either a
# different edition or a different carry-across, and both are worth failing over. Run with
# WORDS_WORDNET and WORDS_OEWN naming the editions, as the slow tier does.
RSpec.describe "the counts carried into Open English WordNet", :slow do
  let(:princeton) { RSpec.configuration.wordnet_dataset }
  let(:oewn) { RSpec.configuration.oewn_dataset }

  before do
    skip "no Princeton WordNet: set WORDS_WORDNET" unless princeton &&
                                                          File.exist?(File.join(princeton, "cntlist"))
    skip "no Open English WordNet: set WORDS_OEWN" unless oewn && File.exist?(File.join(oewn, "index.sense"))
  end

  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  # The edition's own sense index with a carried cntlist beside it, without copying 30 MB of data.
  # Returns the directory and what the carry reported.
  def edition_with_carried_counts
    Dir.mktmpdir("words-carried").tap do |directory|
      (@temporary ||= []) << directory
      File.symlink(File.join(oewn, "index.sense"), File.join(directory, "index.sense"))
      @counts = Words::Data::Oewn::Counts.carry(princeton: File.join(princeton, "cntlist"),
                                                oewn: File.join(oewn, "index.sense"),
                                                out: File.join(directory, "cntlist"))
    end
  end

  it "carries 34,767 of 185,129 senses and leaves the rest without a count" do
    edition_with_carried_counts

    expect(@counts).to eq(senses: 185_129, carried: 34_767, without: 150_362)
  end

  # dog%1:05:00:: is a sense the concordance tagged 42 times; dog%1:18:00:: is one it never tagged,
  # so the first carries a count and the second has none of its own.
  it "answers a carried count through the sense index" do
    index = Words::SenseIndex.open(edition_with_carried_counts)

    expect(index.count_of("n01686848")).to eq 42
    expect(index.count_of("n08550503")).to be_nil
  end
end
