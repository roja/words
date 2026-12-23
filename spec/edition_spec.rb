# frozen_string_literal: true

# The edition a dictionary's notice names. Open English WordNet prints the release's year on the
# line of its notice that carries one, and names its team on a line that carries none: the 2023,
# 2024 and 2025 releases all print 2023, so that year names the release reported as 2025, and a
# year this version does not read is refused rather than labelled with another year.
RSpec.describe "the edition a notice names" do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }

  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  # A copy of the fixture dictionary whose index files carry the notice given in place of the
  # Princeton one they ship with, since the notice is the only thing that tells one edition, and one
  # release of an edition, from another.
  def dictionary_carrying(notice)
    directory = Dir.mktmpdir("words-dictionary")
    FileUtils.cp_r("#{fixture}/.", directory)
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

  # The 2025 release prints 2023 in its notice, so 2023 goes on naming it.
  it "reads the year 2023 as the 2025 release" do
    expect(Words::Edition.of(dictionary_carrying(notice_of(2023)))).to eq :oewn_2025
  end

  # A program pins a release by its year. Open English WordNet's short name goes on naming the
  # release the data gem carries, which is 2025.
  it "is pinned by the name oewn-2026" do
    expect(Words::Edition.named("oewn-2026")).to eq :oewn_2026
    expect(Words::Edition.named("oewn")).to eq :oewn_2025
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
end
