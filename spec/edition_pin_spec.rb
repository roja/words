# frozen_string_literal: true

# The edition a lookup reads, and whether the program is told which: a pinned edition first, then a
# dictionary the user installed on purpose, then the data gem, and the edition reported rather than
# switched in silence. A program that stores synset ids relies on this, because an id names a byte
# offset in one edition's data file and not in another's.
RSpec.describe "the edition a lookup reads" do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }
  let(:princeton) { dictionary_of("Princeton University WordNet 3.0") }
  let(:oewn) { dictionary_of("Open English WordNet 2025") }

  # A home of our own, so that what the environment names is what the gem reads.
  around do |example|
    names = %w[WORDS_EDITION WORDS_DATA_DIR WORDS_CACHE_DIR XDG_DATA_HOME XDG_CACHE_HOME HOME]
    kept = names.to_h { |name| [name, ENV.fetch(name, nil)] }
    names.each { |name| ENV.delete(name) }
    @home = Dir.mktmpdir("words-edition")
    ENV["HOME"] = @home
    ENV["WORDS_DATA_DIR"] = File.join(@home, "data")
    ENV["WORDS_CACHE_DIR"] = File.join(@home, "cache")
    example.run
  ensure
    kept.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
    FileUtils.remove_entry(@home) if @home && File.directory?(@home)
  end

  # A copy of the fixture dictionary carrying the notice of another edition, which is the only thing
  # that tells one edition from another.
  def dictionary_of(notice)
    dir = Dir.mktmpdir("words-dictionary")
    FileUtils.cp_r("#{fixture}/.", dir)
    rewrite_notice(File.join(dir, "index.noun"), notice)
    (@temporary ||= []) << dir
    dir
  end

  def rewrite_notice(path, notice)
    lines = File.readlines(path)
    numbered = lines.each_index.select { |index| lines[index] =~ /\A\s+\d+ / }
    lines[numbered.first] = lines[numbered.first].sub(/\A(\s+\d+ )/, "\\1#{notice} ")
    File.write(path, lines.join)
  end

  after { Array(@temporary).each { |dir| FileUtils.remove_entry(dir) } }

  # A data gem installed beside the bundle: the gem's own directory holding an edition already
  # unpacked, and a gemspec naming it.
  def data_gem_holding(directory, version: "2025.1.0")
    root = Dir.mktmpdir("words-datagem")
    packed = File.join(root, "gems", "#{Words::Data::DataGem::NAME}-#{version}", "data")
    FileUtils.mkdir_p(packed)
    FileUtils.cp_r("#{directory}/.", packed)
    write_data_gem_spec(root, version)
    allow(Gem).to receive(:path).and_return([root])
    (@temporary ||= []) << root
    packed
  end

  # The gemspec a machine keeps for an installed gem, which is where a search finds one.
  def write_data_gem_spec(root, version = "2025.1.0")
    name = Words::Data::DataGem::NAME
    FileUtils.mkdir_p(File.join(root, "specifications"))
    File.write(File.join(root, "specifications", "#{name}-#{version}.gemspec"),
               "Gem::Specification.new do |spec|\n  spec.name = \"#{name}\"\n  spec.version = \"#{version}\"\n" \
               "  spec.summary = \"a dictionary\"\n  spec.authors = [\"Roja\"]\n  spec.files = []\nend\n")
  end

  # A dictionary installed the way `words data install` installs one: the copy, and the pointer
  # naming it, with the choice recorded.
  def install_into_home(directory, release: "princeton-3.0")
    root = File.join(Words::Data.home, "wordnet")
    held = File.join(root, release)
    copy = File.join(held, "copy")
    FileUtils.mkdir_p(copy)
    FileUtils.cp_r("#{directory}/.", copy)
    File.write(File.join(held, Words::Data::Pointer::FILE), "copy\n")
    File.write(File.join(Words::Data.home, Words::Data::CHOICE_FILE), "#{release}\n")
    copy
  end

  describe "a pinned edition" do
    # The pin is what the owner asked for: a program that stores ids says which edition it reads, and
    # the search reads no other.
    it "is read instead of a dictionary of another edition, wherever that one sits" do
      install_into_home(oewn, release: "oewn-2025")
      in_gem = data_gem_holding(princeton)

      expect(Words::Data.directories(:princeton_30).first).to eq in_gem
    end

    # A release is named by its year, so a pin reads that year's copy and passes over a copy of the
    # year before it, which a search would otherwise answer from.
    it "reads the 2026 copy and passes over the 2025 one" do
      older = install_into_home(oewn, release: "oewn-2025")
      newer = install_into_home(dictionary_of("Open English Wordnet 2026 Copyright 2026 " \
                                              "by the Open English Wordnet team."),
                                release: "oewn-2026")
      ENV["WORDS_EDITION"] = "oewn-2026"

      expect(Words::Data.directories(:oewn_2025)).to eq [older]
      expect(Words::Data.directories(:oewn_2026)).to eq [newer]

      words = Words::Wordnet.new(:pure, :search)

      expect(words.dictionary_path.to_s).to eq newer
      expect(words.edition_name).to eq "Open English WordNet 2026"
    ensure
      words&.close!
    end

    it "is refused when it names an edition this version does not read" do
      ENV["WORDS_EDITION"] = "wordnet-1995"

      expect { Words::Wordnet.new(:pure, :search) }
        .to raise_error(Words::BadWordnetDataset, /princeton-3\.0|oewn-2025/)
    end

    # A pin that reads nothing installed would answer from another edition in silence, which is the
    # fault the pin exists to prevent, so it is an error that names what to do about it.
    it "is an error when no installed dictionary holds it" do
      install_into_home(princeton)

      expect { Words::Wordnet.new(:pure, :search, edition: "oewn-2025") }
        .to raise_error(Words::BadWordnetDataset, /Open English WordNet 2025.*words-data-oewn/m)
    end

    it "is accepted by the constructor as well as the environment" do
      installed = install_into_home(princeton)

      words = Words::Wordnet.new(:pure, :search, edition: "princeton-3.0")

      expect(words.dictionary_path.to_s).to eq installed
      expect(words.edition).to eq :princeton_30
    ensure
      words&.close!
    end
  end

  describe "a dictionary the user installed on purpose" do
    # `words data install` is a choice, and installing a data gem afterwards does not take it away:
    # the same machine answers the same way before and after.
    it "is read before the data gem" do
      installed = install_into_home(princeton)
      data_gem_holding(oewn)

      expect(Words::Data.directories.first).to eq installed
    end
  end

  describe "the edition reported" do
    it "names the edition and the year, through the API" do
      words = Words::Wordnet.new(:pure, install_into_home(princeton))

      expect(words.edition).to eq :princeton_30
      expect(words.edition_name).to eq "Princeton WordNet 3.0"
    ensure
      words&.close!
    end

    it "is what the data gem carries, named with its year" do
      words = Words::Wordnet.new(:pure, install_into_home(oewn))

      expect(words.edition).to eq :oewn_2025
      expect(words.edition_name).to eq "Open English WordNet 2025"
    ensure
      words&.close!
    end
  end

  describe "a machine with more than one data gem installed" do
    # The version of the data gem moves with the edition it carries, so a machine that keeps last
    # year's one installed beside this year's has both editions to read, and a pin picks.
    let(:older) { dictionary_of("Open English WordNet 2025") }
    let(:newer) { dictionary_of("Open English WordNet 2026") }

    # Both versions installed beside the bundle, each keeping its own data directory.
    def both_data_gems
      root = Dir.mktmpdir("words-datagem")
      (@temporary ||= []) << root
      packed = { "2025.1.0" => older, "2026.1.0" => newer }.to_h do |version, directory|
        [version, data_gem_in(root, directory, version)]
      end
      allow(Gem).to receive(:path).and_return([root])
      packed
    end

    # One version of the gem under a gem home, unpacked, with the gemspec naming it.
    def data_gem_in(root, directory, version)
      path = File.join(root, "gems", "#{Words::Data::DataGem::NAME}-#{version}", "data")
      FileUtils.mkdir_p(path)
      FileUtils.cp_r("#{directory}/.", path)
      write_data_gem_spec(root, version)
      path
    end

    it "offers every installed data gem's directory, newest first" do
      packed = both_data_gems

      expect(Words::Data::DataGem.directories).to eq [packed["2026.1.0"], packed["2025.1.0"]]
      expect(Words::Data::DataGem.directory).to eq packed["2026.1.0"]
    end

    it "reads the 2026 one when nothing is pinned" do
      packed = both_data_gems

      words = Words::Wordnet.new(:pure, :search)

      expect(words.dictionary_path.to_s).to eq packed["2026.1.0"]
      expect(words.edition).to eq :oewn_2026
    ensure
      words&.close!
    end

    it "reads the 2025 one when 2025 is pinned" do
      packed = both_data_gems

      words = Words::Wordnet.new(:pure, :search, edition: "oewn-2025")

      expect(words.dictionary_path.to_s).to eq packed["2025.1.0"]
      expect(words.edition).to eq :oewn_2025
    ensure
      words&.close!
    end

    it "reads the 2026 one when 2026 is pinned" do
      packed = both_data_gems

      words = Words::Wordnet.new(:pure, :search, edition: "oewn-2026")

      expect(words.dictionary_path.to_s).to eq packed["2026.1.0"]
      expect(words.edition).to eq :oewn_2026
    ensure
      words&.close!
    end

    # The newest data gem carries 2026, so a machine with only it installed has no 2025 to read and
    # is told how to keep one rather than answered from another edition in silence.
    it "says how to keep a 2025 copy when only 2026 is installed and 2025 is pinned" do
      data_gem_holding(newer, version: "2026.1.0")

      expect { Words::Wordnet.new(:pure, :search, edition: "oewn-2025") }
        .to raise_error(Words::BadWordnetDataset,
                        /Open English WordNet 2025.*words-data-oewn.*2025\.1\.0.*unpack/m)
    end
  end

  describe "the oewn short name" do
    it "names 2026, which is the edition the data gem now carries" do
      expect(Words::Edition.named("oewn")).to eq :oewn_2026
    end

    it "pins 2026 when a program uses it" do
      packed = data_gem_holding(dictionary_of("Open English WordNet 2026"), version: "2026.1.0")
      ENV["WORDS_EDITION"] = "oewn"

      words = Words::Wordnet.new(:pure, :search)

      expect(words.dictionary_path.to_s).to eq packed
      expect(words.edition).to eq :oewn_2026
    ensure
      words&.close!
    end
  end

  describe "the data gem" do
    # Under Bundler the loaded gem set is the bundle's, so a gem installed beside it is not in that
    # set: the search reads every gem path rather than the loaded set, or the same machine answers
    # differently inside and outside a bundle.
    it "is found even when it is not in the set of gems a bundle loaded" do
      found = data_gem_holding(oewn)

      expect(Words::Data::DataGem.directory).to eq found
    end
  end

  describe "a directory whose edition cannot be told apart" do
    # A copy that prints the year the 2023, 2024 and 2025 releases all print, and whose data files
    # are not the 2025 release's: one of the releases this version refuses.
    let(:refused) { dictionary_of("Open English Wordnet 2023 Copyright 2023 by the Open English Wordnet team.") }

    # A search passes over a directory whose edition it cannot read, as it passes over any other,
    # and reads the one beside it that it can.
    it "is passed over by a search, which reads an edition it can" do
      install_into_home(refused, release: "oewn-2023")
      readable = install_into_home(princeton)

      expect(Words::Data.directories).not_to include(File.dirname(File.dirname(refused)))
      expect(Words::Wordnet.new(:pure, :search).dictionary_path.to_s).to eq readable
    end

    # A pin of 2025 reads only a copy that is the 2025 release, so a refused copy is never read in
    # its place.
    it "is never read when 2025 is pinned" do
      install_into_home(refused, release: "oewn-2023")

      expect { Words::Wordnet.new(:pure, :search, edition: "oewn-2025") }
        .to raise_error(Words::BadWordnetDataset, /Open English WordNet 2025/)
    end
  end

  describe "a synset id from another edition" do
    # An id names a byte offset in one edition's data file. Where no synset begins there, the answer
    # says so and names the edition read, because a nil is what a program that stores ids mishandles.
    it "says plainly that the edition read holds no synset at that id" do
      words = Words::Wordnet.new(:pure, install_into_home(princeton))

      expect { words.synset("n99999999") }
        .to raise_error(Words::BadWordnetDataset, /Princeton WordNet 3\.0/)
    ensure
      words&.close!
    end
  end
end
