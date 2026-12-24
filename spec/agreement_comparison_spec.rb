# frozen_string_literal: true

# The comparison behind the agreement claim is an instrument, so it is fed answers with a known
# fault and has to report it: a comparison that passes everything would pass the claim too.
RSpec.describe AgreementDetails do
  # A sense as a golden file keeps it, with the attributes a test changes named.
  def sense(overrides = {})
    { "id" => "n00000001",
      "lemmas" => %w[mouse],
      "definition" => "a rodent",
      "examples" => ["a mouse ran"],
      "sense_keys" => ["mouse%1:05:00::"],
      "relations" => { "hypernym" => %w[hypernym:::n00000002] } }.merge(overrides)
  end

  def answer(*senses)
    { "absent" => false, "senses" => senses }
  end

  it "reports no difference between an answer and itself" do
    expect(described_class.differences(answer(sense), answer(sense))).to be_empty
  end

  it "reports a sense the gem answered that the reader did not" do
    found = answer(sense("id" => "n00000009"))

    expect(described_class.differences(answer(sense), found).first).to match(/senses: expected .*n00000001/)
  end

  it "reports a lemma's spelling" do
    found = answer(sense("lemmas" => %w[mice]))

    expect(described_class.differences(answer(sense), found).join).to match(/n00000001 lemmas: .*mice/)
  end

  it "reports an example that differs" do
    found = answer(sense("examples" => ["a mouse runs"]))

    expect(described_class.differences(answer(sense), found).join).to match(/examples/)
  end

  it "reports a definition that differs" do
    found = answer(sense("definition" => "a rat"))

    expect(described_class.differences(answer(sense), found).join).to match(/definition: .*a rat/)
  end

  # The reader writes the examples into the gloss, so both definitions are cut at the first
  # semicolon: what a reader says after it is not a disagreement.
  it "takes the definition to the first semicolon on both sides" do
    reader = answer(sense("definition" => "a rodent; a mouse"))

    expect(described_class.differences(reader, answer(sense))).to be_empty
  end

  it "reports a sense key that differs" do
    found = answer(sense("sense_keys" => ["mouse%1:05:01::"]))

    expect(described_class.differences(answer(sense), found).join).to match(/sense keys/)
  end

  # Open English WordNet writes a hyphen inside a lemma as two, so its keys read "3--d" for the
  # lemma "3-D": the two spellings are the same key.
  it "takes a run of hyphens in a key as one" do
    reader = answer(sense("sense_keys" => ["3--d%1:05:00::"]))
    found = answer(sense("sense_keys" => ["3-d%1:05:00::"]))

    expect(described_class.differences(reader, found)).to be_empty
  end

  it "reports a relation the reader holds and the gem does not" do
    found = answer(sense("relations" => { "hypernym" => [], "hyponym" => %w[hyponym:::n00000003] }))

    expect(described_class.differences(answer(sense), found).join).to match(/hypernym/)
  end

  # The reader climbs a dictionary, so the order it lists the paths in follows its own walk and not
  # the dictionary's bytes: the same paths in another order are the same answer.
  it "reports no difference between the same hypernym paths in another order" do
    reader = answer(sense("hypernym_paths" => [%w[n00000002 n00000001], %w[n00000003 n00000001]]))
    found = answer(sense("hypernym_paths" => [%w[n00000003 n00000001], %w[n00000002 n00000001]]))

    expect(described_class.differences(reader, found)).to be_empty
  end

  it "reports a hypernym path that differs, naming the sense" do
    reader = answer(sense("hypernym_paths" => [%w[n00000002 n00000001]]))
    found = answer(sense("hypernym_paths" => [%w[n00000004 n00000001]]))

    expect(described_class.differences(reader, found).join).to match(/n00000001 hypernym_paths:/)
  end

  it "reports a depth that differs, naming the sense and the depth" do
    reader = answer(sense("min_depth" => 2, "max_depth" => 3))
    found = answer(sense("min_depth" => 2, "max_depth" => 4))

    expect(described_class.differences(reader, found).join).to match(/n00000001 max_depth: .*4/)
  end

  it "reports a term one side answers and the other does not" do
    expect(described_class.differences({ "absent" => true, "senses" => [] }, answer(sense)).join)
      .to match(/answered, the reader answers nothing/)
    expect(described_class.differences(answer(sense), { "absent" => true, "senses" => [] }).join)
      .to match(/nothing, the reader answers 1 sense/)
  end

  # A reader lists a synset once per lemma of the term it holds, so a sense of "a" that holds both
  # "A" and "a" arrives twice; one synset is one sense, and the gem answers it once.
  it "counts a synset the reader lists twice as one sense" do
    reader = answer(sense("lemmas" => %w[A a]), sense("lemmas" => %w[A a]))

    expect(described_class.differences(reader, answer(sense("lemmas" => %w[A a])))).to be_empty
  end
end
