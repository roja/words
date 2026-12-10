# frozen_string_literal: true

# The recorder is a measuring instrument: it records what an outside reader answers for a whole
# dictionary, and the nightly tier reads a disagreeing block as the gem's fault. Nothing tested it,
# so three drifts sat in one block until a trace found them. Each drift is a fault here, over a
# fixture dictionary written by `spec/support/recorder_fixture.rb`, and each fails one example only,
# so a failure names the rule that broke rather than the block it is in.
RSpec.describe RecorderFixture do
  around do |example|
    Dir.mktmpdir("recorder") do |directory|
      @answers = described_class.answers(described_class.write(directory))
      example.run
    end
  end

  # A lookup answers a form through its base form: `abandoned` is an adjective of its own and the
  # form of `abandon`, so the lookup answers 31 where a recorder that read the spelling alone
  # answers 1.
  it "counts a form through the base form the exception lists name" do
    expect(@answers["base_form"]).to eq "abandoned\t31"
  end

  # A count comes from the dictionary's own index, not from the `cntlist.rev` beside it, which spells
  # a satellite adjective's key with the data file's marker: `above%5:00:00:preceding(a):00` is the
  # key `above%5:00:00:preceding:00`, and a recorder that read the count list misses it.
  it "reads a count from the index rather than the count list beside it" do
    expect(@answers["tags"]["a|1234|above"]).to eq 13
    expect(@answers["from_index"]["above"]).to eq "13"
  end

  # An index that lists one sense of a word twice names one sense: `canvass` is filed as a noun twice
  # and is counted 2, where a recorder that added each listing counts it 4.
  it "counts a sense once however many times the index lists it" do
    expect(@answers["one_listing"]).to eq "canvass\t2"
  end

  # A copy of an edition can carry every count outside its index: the data gem's copy of Open
  # English WordNet 2025 writes a zero against all 185,129 senses of `index.sense` and counts 34,767
  # of them in a `cntlist` beside it, which the gem fills a zero from. A recorder that read the index
  # alone would record nothing for every tagged sense of that copy and report the gem's answers as
  # its fault, which is the whole-copy mistake #46 found.
  it "reads a count a copy carries in the cntlist beside an index that writes every one as zero" do
    expect(@answers["counts"]["a00009500"]).to eq "7"
    expect(@answers["tags"]["a|9500|resting"]).to eq 7
  end

  # Open English WordNet 2025's export writes a hyphen inside a lemma as two, in the sense key, and
  # 7,729 of that edition's keys are one: `3--hitter%1:04:00::` is the lemma `3-hitter`. A recorder
  # that read the key's letters as its lemma answers nothing for every such word, which a recording
  # of a copy whose counts are all zero cannot show: this is the fault the data gem's copy found.
  it "reads a lemma whose key writes its hyphen as two" do
    expect(@answers["from_index"]["3-hitter"]).to eq "3"
  end

  # The two shapes that are not faults: a zero the index writes and no count list carries stays
  # nothing rather than becoming a count of zero, and a satellite adjective is counted with the
  # adjectives.
  it "leaves a zero as nothing, and counts a satellite with the adjectives" do
    expect(@answers["counts"]["a00009184"]).to eq ""
    expect(@answers["counts"]["a00001234"]).to eq "13"
    expect(@answers["from_index"]["idle"]).to eq ""
  end
end
