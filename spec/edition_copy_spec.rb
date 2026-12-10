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

  # A dictionary of one sense, with the count its index writes and any a cntlist carries beside it. Each
  # call writes a directory of its own, so a list one example leaves cannot stand in for the next shape's.
  def dictionary(index_count:, carried: nil)
    directory = Dir.mktmpdir("copy", @directory)
    File.write(File.join(directory, "index.sense"), "mouse%1:05:00:: 00000001 1 #{index_count}\n")
    File.write(File.join(directory, "cntlist"), "#{carried} mouse%1:05:00:: 1 0\n") if carried
    directory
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

  # The three shapes a copy's counts take, which the tier compares one recording at a time: a release
  # that counts in its index, a copy that counts in the list beside an index of zeros, and a copy that
  # counts nowhere at all, which is the release Open English WordNet 2025 ships.
  it "says where a copy keeps its counts" do
    expect(described_class.counts_source(dictionary(index_count: 14, carried: 14))).to eq :index
    expect(described_class.counts_source(dictionary(index_count: 0, carried: 7))).to eq :cntlist
    expect(described_class.counts_source(dictionary(index_count: 0))).to eq :none
  end

  # A copy whose counts were filled into its index and whose list was left beside it is a third copy,
  # and it reads as a release: the check that names a sense is the one the tier refuses on, so a copy
  # identified by where a zero sits has to read this one the way the tier will. It is why the tier
  # asks this shape's question rather than one about the list's presence.
  it "reads a copy that counts in its index and still carries a list as the index's" do
    expect(described_class.counts_source(dictionary(index_count: 14, carried: 7))).to eq :index
  end
end
