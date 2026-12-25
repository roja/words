# frozen_string_literal: true

# A data file's entry is read as UTF-8 whatever locale the process runs in. WordNet's files are not
# plain ASCII: Open English WordNet writes accented lemmas and glosses, and a line that quotes 72°
# has to read back as those bytes. A process whose default external encoding is US-ASCII, as a
# minimal container's is, would otherwise raise, and one running under a Windows codepage would
# answer the bytes decoded as that codepage.
RSpec.describe "the encoding a data line is read in" do
  let(:fixture) { PaddedDictionary.for_fixture }

  # The line the fixture holds a degree sign on, which its gloss quotes four times.
  let(:non_ascii_id) { "n15047167" }
  let(:gloss) do
    "a pentagon in which the angles are all equal, and the sides all equal.; " \
      "\"A regular pentagon has five lines of reflectional symmetry, and rotational symmetry of " \
      "order 5 (through 72°, 144°, 216° and 288°).\""
  end

  # Reads a lookup with the process's default external encoding set to the one given, and puts the
  # encoding back afterwards: every other read of a file in the suite expects the host's.
  def under_default_external(encoding)
    original = Encoding.default_external
    Encoding.default_external = encoding
    yield
  ensure
    Encoding.default_external = original
  end

  it "answers a UTF-8 gloss under US-ASCII, as a minimal container's process has" do
    under_default_external(Encoding::US_ASCII) do
      words = Words::Wordnet.new(:pure, fixture)
      found = words.synset(non_ascii_id)

      expect(found.gloss).to eq gloss
      expect(found.gloss.encoding).to eq Encoding::UTF_8
      expect(found.gloss).to be_valid_encoding
      expect(found.definition).to eq "a pentagon in which the angles are all equal, and the sides all equal."
    ensure
      words&.close!
    end
  end

  it "answers a UTF-8 gloss under Windows-1252, with the degree sign spelled as the file writes it" do
    under_default_external(Encoding::Windows_1252) do
      words = Words::Wordnet.new(:pure, fixture)
      found = words.synset(non_ascii_id)

      expect(found.gloss).to eq gloss
      expect(found.gloss.encoding).to eq Encoding::UTF_8
      expect(found.gloss).not_to include "72Â°"
      expect(found.examples.first).to include "72°"
    ensure
      words&.close!
    end
  end

  it "reads the same line under each locale a host may run in" do
    [Encoding::US_ASCII, Encoding::Windows_1252, Encoding::UTF_8].each do |encoding|
      under_default_external(encoding) do
        words = Words::Wordnet.new(:pure, fixture)
        expect(words.synset(non_ascii_id).gloss).to eq gloss
      ensure
        words&.close!
      end
    end
  end
end
