# frozen_string_literal: true

# The check that tells one copy of an edition from another, since the tier's recording speaks for one
# copy: a copy that moves its counts out of the index would otherwise be compared with a recording of
# the release and reported as a hundred thousand wrong answers. Each shape is fed to it, so a check
# that answered nil for everything could not pass.
RSpec.describe EditionCopy do
  around do |example|
    Dir.mktmpdir("edition-copy") do |directory|
      @directory = directory
      example.run
    end
  end

  # A dictionary of one sense, with the count its index writes and any a cntlist carries beside it.
  def dictionary(index_count:, carried: nil)
    File.write(File.join(@directory, "index.sense"), "mouse%1:05:00:: 00000001 1 #{index_count}\n")
    File.write(File.join(@directory, "cntlist"), "#{carried} mouse%1:05:00:: 1 0\n") if carried
    @directory
  end

  # A release's own files: the index holds the count, and a cntlist that repeats it changes nothing.
  # Princeton WordNet 3.0 and Open English WordNet 2025's release are both read this way.
  it "passes a copy whose cntlist repeats the counts its index holds" do
    expect(described_class.counts_outside_the_index(dictionary(index_count: 14, carried: 14))).to be_nil
  end

  it "passes a copy that carries no cntlist at all" do
    expect(described_class.counts_outside_the_index(dictionary(index_count: 0))).to be_nil
  end

  # The data gem's copy: the index writes zero throughout and the cntlist carries the count.
  it "names a sense the cntlist counts and the index leaves at zero" do
    expect(described_class.counts_outside_the_index(dictionary(index_count: 0, carried: 7)))
      .to eq ["mouse%1:05:00::", 7]
  end
end
