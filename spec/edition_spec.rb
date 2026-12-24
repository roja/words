# frozen_string_literal: true

# The edition a dictionary's notice names. Open English WordNet prints the release's year on the
# line of its notice that carries one, and names its team on a line that carries none: the 2023,
# 2024 and 2025 releases all print 2023, so that year tells them apart only with the data files,
# and a copy whose data files are not the 2025 release's is refused rather than labelled with
# another year.
RSpec.describe "the edition a notice names" do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }
  # The line the 2025 release begins at the offset it names for the synset `dog`.
  let(:dog_line) { "01686848 05 n 03 dog 0 domestic_dog 0 Canis_familiaris 0 021 @ 01686331 n 0000" }

  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  # A copy of the fixture dictionary whose index files carry the notice given in place of the
  # Princeton one they ship with, since the notice is the only thing that tells one edition, and one
  # release of an edition, from another. The data file is laid out at the offsets its ids name, as
  # the padded fixture lays it out, so a line can be put where the 2025 release has one.
  def dictionary_carrying(notice)
    directory = Dir.mktmpdir("words-dictionary")
    FileUtils.cp_r("#{PaddedDictionary.for_fixture}/.", directory)
    %w[noun verb adj adv].each { |pos| rewrite_notice(File.join(directory, "index.#{pos}"), notice) }
    (@temporary ||= []) << directory
    directory
  end

  # The numbered lines at the head of an index file are its notice, and the entries follow them.
  def rewrite_notice(path, notice)
    lines = File.readlines(path)
    numbered = lines.each_index.select { |index| lines[index] =~ /\A\s+\d+ / }
    File.write(path, (lines[0...numbered.first] + numbered_notice(notice) + lines[(numbered.last + 1)..]).join)
  end

  # The notice as the files write it, one numbered line each.
  def numbered_notice(notice)
    notice.each_with_index.map { |line, index| "#{(index + 1).to_s.rjust(3)} #{line}\n" }
  end

  # Puts the line given at the 2025 release's offset in a data file, with a newline before it. The
  # file is written in binary mode: text mode writes a carriage return before the newline on
  # Windows and moves the line off the offset its id names.
  def write_at_dog_offset(directory, line)
    path = File.join(directory, "data.noun")
    File.open(path, "r+b") do |file|
      file.seek(1_686_848 - 1)
      file.write("\n#{line}")
    end
  end

  # The notice Open English WordNet prints at the head of every file it ships, as the release gives
  # it: the team is named without a year, the release's year sits on a line of its own, and the
  # licence terms below it name Princeton WordNet as well.
  def notice_of(year)
    ["This software and database is being provided to you, the LICENSEE, by",
     "the Open English Wordnet team under the Creative Commons Attribution 4.0",
     "International License (CC-BY 4.0).",
     "",
     "Open English Wordnet #{year} Copyright #{year} by the Open English Wordnet team.",
     "",
     "WordNet 3.1 Copyright 2011 by Princeton University.  All rights reserved.",
     "",
     "The name of Princeton University or Princeton may not be used in",
     "advertising or publicity pertaining to distribution of the software."]
  end

  # A notice that names the team and carries no year anywhere, which is not a notice this version
  # reads: the year is what names the release, so a notice without one names none.
  def notice_without_a_year
    notice_of(2026).reject { |line| line.include?("Copyright 2026") }
  end

  it "names the 2026 release by its year, and reports it so" do
    words = Words::Wordnet.new(:pure, dictionary_carrying(notice_of(2026)))

    expect(words.edition).to eq :oewn_2026
    expect(words.edition_name).to eq "Open English WordNet 2026"
  ensure
    words&.close!
  end

  # The 2023, 2024 and 2025 releases all print 2023 in their notices, so the data files tell them
  # apart: the 2025 release holds `dog` at the offset its id names, and the other two do not.
  it "reads a 2023 notice as the 2025 release when the data file holds the 2025 line" do
    directory = dictionary_carrying(notice_of(2023))
    write_at_dog_offset(directory, dog_line)

    expect(Words::Edition.of(directory)).to eq :oewn_2025
  end

  # A copy whose data file is shorter than the offset, or holds another line there, is one of the
  # releases the notice cannot tell from 2025's, and it is refused rather than read as 2025.
  it "refuses a 2023 notice when no line starts at the 2025 offset" do
    directory = dictionary_carrying(notice_of(2023))

    expect { Words::Edition.of(directory) }
      .to raise_error(Words::BadWordnetDataset) { |error|
        expect(error.message).to include("Open English Wordnet 2023")
        expect(error.message).to include("2023, 2024 and 2025 releases all print")
        expect(error.message).to include("Open English WordNet 2025")
      }
  end

  it "refuses a 2023 notice when the data file is shorter than the 2025 offset" do
    directory = dictionary_carrying(notice_of(2023))
    File.truncate(File.join(directory, "data.noun"), 1_000_000)

    expect { Words::Edition.of(directory) }
      .to raise_error(Words::BadWordnetDataset, /Open English Wordnet 2023/)
  end

  it "refuses a 2023 notice when another synset's line starts at the 2025 offset" do
    directory = dictionary_carrying(notice_of(2023))
    write_at_dog_offset(directory, "02084071 05 n 03 dog 0 domestic_dog 0 Canis_familiaris 0 021 @ 01686331 n 0000")

    expect { Words::Edition.of(directory) }
      .to raise_error(Words::BadWordnetDataset, /Open English Wordnet 2023.*not the 2025 release's/m)
  end

  # A program pins a release by its year. Open English WordNet's short name names the release the
  # data gem carries, which is 2026.
  it "is pinned by the name oewn-2026" do
    expect(Words::Edition.named("oewn-2026")).to eq :oewn_2026
    expect(Words::Edition.named("oewn")).to eq :oewn_2026
  end

  it "refuses a later year, and names it beside the editions this version reads" do
    expect { Words::Edition.of(dictionary_carrying(notice_of(2027))) }
      .to raise_error(Words::BadWordnetDataset) { |error|
        expect(error.message).to include("2027")
        expect(error.message).to include("Open English WordNet 2026")
      }
  end

  it "refuses a notice that names the team and carries no year" do
    expect { Words::Edition.of(dictionary_carrying(notice_without_a_year)) }
      .to raise_error(Words::BadWordnetDataset, /no edition this version reads/)
  end

  # The release itself, when a machine names it: the notice above is the one it ships, and a copy
  # that answered another synset at dog's first id would be the copy of another release.
  it "reads a real 2026 copy when WORDS_OEWN_2026 names one", :slow do
    dataset = RSpec.configuration.oewn2026_dataset
    skip "no Open English WordNet 2026 dictionary: set WORDS_OEWN_2026 to a directory of data files" unless dataset

    words = Words::Wordnet.new(:pure, dataset)

    expect(words.edition).to eq :oewn_2026
    expect(words.find("dog").nouns.first.synset_id).to eq "n01686849"
    expect(words.synset("n05323872").sense_keys).to include "3-d%1:09:00::"
  ensure
    words&.close!
  end

  # The real 2025 copy prints 2023 in its notice as the other two do, and its data files are the
  # ones that tell it from them.
  it "reads a real 2025 copy when WORDS_OEWN names one", :slow do
    dataset = RSpec.configuration.oewn_dataset
    skip "no Open English WordNet 2025 dictionary: set WORDS_OEWN to a directory of data files" unless dataset

    expect(Words::Edition.of(dataset)).to eq :oewn_2025
  end

  # A real 2023 or 2024 copy prints the same notice and holds another release's data files, so it
  # cannot be told from 2025's and is refused.
  [["2023", :oewn2023_dataset], ["2024", :oewn2024_dataset]].each do |year, setting|
    it "refuses a real #{year} copy when WORDS_OEWN_#{year} names one", :slow do
      dataset = RSpec.configuration.public_send(setting)
      skip "no Open English WordNet #{year} dictionary: set WORDS_OEWN_#{year} to data files" unless dataset

      expect { Words::Edition.of(dataset) }.to raise_error(Words::BadWordnetDataset, /Open English Wordnet 2023/)
    end
  end
end
