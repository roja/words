# frozen_string_literal: true

require_relative "../words-data-oewn/lib/words/data/oewn/counts"

RSpec.describe Words::Data::Oewn::Counts do
  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  # A Princeton cntlist and an edition's sense index, written into a directory of their own.
  def files(princeton_lines, oewn_lines)
    Dir.mktmpdir("words-counts").tap do |directory|
      (@temporary ||= []) << directory
      File.write(File.join(directory, "princeton"), princeton_lines.join)
      File.write(File.join(directory, "index.sense"), oewn_lines.join)
      @directory = directory
    end
  end

  def carry(princeton_lines, oewn_lines)
    directory = files(princeton_lines, oewn_lines)
    described_class.carry(princeton: File.join(directory, "princeton"),
                          oewn: File.join(directory, "index.sense"),
                          out: File.join(directory, "cntlist"))
    File.read(File.join(directory, "cntlist"))
  end

  describe "a count carried by sense key" do
    it "writes the count under the key the edition spells" do
      expect(carry(["14 mouse%1:05:00:: 1\n"], ["mouse%1:05:00:: 02330245 1 0\n"]))
        .to eq "14 mouse%1:05:00:: 1\n"
    end

    # Open English WordNet writes a character a key cannot hold as an escape, so the same sense is
    # spelled two ways in the two editions and the count has to travel across that difference.
    it "matches a key the edition writes with an escape" do
      expect(carry(["2 'hood%1:14:01:: 1\n"], ["-apos-hood%1:14:01:: 07568727 1 0\n"]))
        .to eq "2 -apos-hood%1:14:01:: 1\n"
    end

    it "matches a key the edition writes with a hyphen as two" do
      expect(carry(["1 3-d%3:01:00:: 1\n"], ["3--d%3:01:00:: 02038014 1 0\n"]))
        .to eq "1 3--d%3:01:00:: 1\n"
    end

    # A count the edition's edition does not have is absent from the file, so that a sense with no
    # count reads as none rather than as zero.
    it "leaves a sense Princeton holds no count for absent" do
      expect(carry(["14 mouse%1:05:00:: 1\n"], ["bat%1:05:00:: 02139199 1 0\n"])).to eq ""
    end

    it "counts what it wrote, what it read and what it left out" do
      directory = files(["14 mouse%1:05:00:: 1\n"], ["mouse%1:05:00:: 02330245 1 0\n",
                                                     "bat%1:05:00:: 02139199 1 0\n"])
      counts = described_class.carry(princeton: File.join(directory, "princeton"),
                                     oewn: File.join(directory, "index.sense"),
                                     out: File.join(directory, "cntlist"))
      expect(counts).to eq(senses: 2, carried: 1, without: 1)
    end
  end

  describe "a count it must refuse to carry" do
    # Two Princeton keys that read as one would let a sense take the other's count, which is a wrong
    # answer rather than a missing one.
    it "refuses two Princeton keys that share a spelling" do
      expect { carry(["14 3-d%3:01:00:: 1\n", "9 3--d%3:01:00:: 1\n"], ["3-d%3:01:00:: 02038014 1 0\n"]) }
        .to raise_error(ArgumentError, /3-d/)
    end
  end
end
