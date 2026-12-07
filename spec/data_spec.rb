# frozen_string_literal: true

require "rubygems/package"
require "zlib"

RSpec.describe Words::Data do
  around do |example|
    Dir.mktmpdir("words-data-spec") do |directory|
      @data_dir = directory
      example.run
    end
  end

  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  # Names the data directory, and puts back whatever was named before.
  def with_data_dir(value)
    original = ENV.fetch("WORDS_DATA_DIR", nil)
    ENV["WORDS_DATA_DIR"] = value
    yield
  ensure
    ENV["WORDS_DATA_DIR"] = original
  end

  # A directory with a dictionary in it, which a search has to find by its data file alone.
  def dictionary(directory)
    FileUtils.mkdir_p(File.join(@data_dir, "wordnet", directory))
    FileUtils.touch(File.join(@data_dir, "wordnet", directory, "data.noun"))
    File.join(@data_dir, "wordnet", directory)
  end

  # An archive shaped as a release ships one: the data files under a directory of their own, and
  # the licence beside it.
  def archive(members)
    path = File.join(@data_dir, "archive.tar.gz")
    File.open(path, "wb") { |file| write_archive(file, members) }
    path
  end

  def write_archive(file, members)
    Zlib::GzipWriter.wrap(file) do |gzip|
      Gem::Package::TarWriter.new(gzip) do |tar|
        members.each { |name, body| add_member(tar, name, body) }
      end
    end
  end

  def add_member(tar, name, body)
    tar.add_file_simple(name, 0o644, body.bytesize) { |write| write.write(body) }
  end

  describe "where a dictionary is kept" do
    it "keeps it in the directory WORDS_DATA_DIR names" do
      with_data_dir(@data_dir) { expect(described_class.home).to eq @data_dir }
    end

    # An empty value is how a user says the gem keeps no dictionary of its own, so it is not the
    # same as an unset one.
    it "keeps none when WORDS_DATA_DIR is empty" do
      with_data_dir("") do
        expect(described_class.home).to be_nil
        expect { described_class.directory(described_class::RELEASES.fetch("princeton-3.0")) }
          .to raise_error(Words::BadWordnetDataset, /WORDS_DATA_DIR/)
      end
    end

    it "installs a release under a directory named after it" do
      release = described_class::RELEASES.fetch("princeton-3.0")

      with_data_dir(@data_dir) do
        expect(described_class.directory(release)).to eq File.join(@data_dir, "wordnet", "princeton-3.0")
      end
    end

    # A pointer is a file on disk, so it can be wrong: one that names something outside the
    # directory that holds it, or a copy that has gone, is passed over rather than followed, and the
    # directory itself is read. A wrong pointer therefore leaves a dictionary unread, never one read
    # from somewhere else.
    it "reads the copy its pointer names, and passes over a pointer that names nothing there" do
      release = described_class::RELEASES.fetch("princeton-3.0")
      edition = File.join(@data_dir, "wordnet", "princeton-3.0")
      FileUtils.mkdir_p(File.join(edition, "copy"))
      pointer = File.join(edition, described_class::Pointer::FILE)

      with_data_dir(@data_dir) do
        File.write(pointer, "copy\n")
        expect(described_class.directory(release)).to eq File.join(edition, "copy")

        File.write(pointer, "../../elsewhere\n")
        expect(described_class.directory(release)).to eq edition

        File.write(pointer, "gone\n")
        expect(described_class.directory(release)).to eq edition
      end
    end
  end

  describe "the search for a dictionary" do
    # The system locations are emptied so that the answer is the data directory's alone, whatever
    # this machine has installed.
    it "finds the dictionary a fetch installed" do
      path = dictionary("princeton-3.0")

      with_data_dir(@data_dir) do
        stub_const("Words::DEFAULT_WORDNET_LOCATIONS", [])
        expect(Words::Wordnet.send(:locate_wordnet, :search).to_s).to eq path
      end
    end

    it "finds a dictionary the user unpacked under the data directory by hand" do
      path = dictionary("oewn-2025")

      with_data_dir(@data_dir) do
        stub_const("Words::DEFAULT_WORDNET_LOCATIONS", [])
        expect(Words::Wordnet.send(:locate_wordnet, :search).to_s).to eq path
      end
    end

    # A data gem carries an edition already unpacked, so a machine that installed it needs no
    # download and no zip reader.
    it "tries the edition a data gem carries before one a fetch wrote" do
      dictionary("princeton-3.0")
      packed = File.join(@data_dir, "gem", "data")
      FileUtils.mkdir_p(packed)
      FileUtils.touch(File.join(packed, "data.noun"))
      specification = instance_double(Gem::Specification, full_gem_path: File.join(@data_dir, "gem"))
      allow(Gem::Specification).to receive(:find_by_name).with(Words::Data::DataGem::NAME).and_return(specification)

      with_data_dir(@data_dir) { expect(described_class.directories.first).to eq packed }
    end

    it "searches the data directory alone when no data gem is installed" do
      allow(Gem::Specification).to receive(:find_by_name).and_raise(Gem::LoadError)
      dictionary("princeton-3.0")

      with_data_dir(@data_dir) do
        expect(described_class.directories.first).to eq File.join(@data_dir, "wordnet")
      end
    end

    it "finds a data gem's edition even when no data directory is named" do
      packed = File.join(@data_dir, "gem", "data")
      FileUtils.mkdir_p(packed)
      specification = instance_double(Gem::Specification, full_gem_path: File.join(@data_dir, "gem"))
      allow(Gem::Specification).to receive(:find_by_name).with(Words::Data::DataGem::NAME).and_return(specification)

      with_data_dir("") { expect(described_class.directories).to eq [packed] }
    end

    # A dictionary the user asked for is read in place of one the system installed: a fetch or a
    # data gem is the copy chosen here, and the system's own is the fallback for a machine where
    # nothing was fetched.
    it "tries a dictionary it fetched before one installed on the system" do
      fetched = dictionary("princeton-3.0")
      system_dir = File.join(@data_dir, "system")
      FileUtils.mkdir_p(system_dir)
      FileUtils.touch(File.join(system_dir, "data.noun"))

      with_data_dir(@data_dir) do
        stub_const("Words::DEFAULT_WORDNET_LOCATIONS", [system_dir])
        expect(Words::Wordnet.send(:locate_wordnet, :search).to_s).to eq fetched
      end
    end

    # A machine with neither: the complaint says what to do about it rather than only that it
    # failed.
    it "names the command that fetches one when there is no dictionary at all" do
      with_data_dir(@data_dir) do
        stub_const("Words::DEFAULT_WORDNET_LOCATIONS", [])
        expect { Words::Wordnet.new }
          .to raise_error(Words::BadWordnetDataset, /words data install/)
      end
    end
  end

  describe "unpacking an archive" do
    let(:release) { described_class::RELEASES.fetch("princeton-3.0") }

    it "writes the data files and the licence, and passes over the rest of the archive" do
      path = archive(
        "WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
        "WordNet-3.0/dict/index.noun" => "animal n 1 1 @ 00000000\n",
        "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n",
        "WordNet-3.0/README" => "not part of a dictionary\n"
      )
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")

      described_class.unpack(release, path, destination)
      live = described_class::Pointer.live(destination)

      expect(File.read(File.join(live, "data.noun"))).to eq "00000000 05 n 00 animal\n"
      expect(File.read(File.join(live, "index.noun"))).to eq "animal n 1 1 @ 00000000\n"
      expect(File.read(File.join(live, Words::Data::LICENCE_FILE))).to eq "WordNet Release 3.0\n"
      expect(File).not_to exist(File.join(live, "README"))
    end

    # The notice travels with the data: what it is, where it came from, and the terms.
    it "writes the notice the dictionary travels with" do
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
                     "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")

      described_class.unpack(release, path, destination)

      notice = File.read(File.join(described_class::Pointer.live(destination), Words::Data::NOTICE_FILE))
      expect(notice).to include "Princeton WordNet 3.0"
      expect(notice).to include release.url
      expect(notice).to include "Copyright 2006 by Princeton University"
    end

    it "refuses an archive that holds no data files" do
      path = archive("WordNet-3.0/README" => "nothing here\n")

      expect { described_class.unpack(release, path, File.join(@data_dir, "princeton-3.0")) }
        .to raise_error(Words::BadWordnetDataset, %r{holds no data files under WordNet-3\.0/dict})
    end

    # A dictionary an earlier version unpacked sits where this one keeps its copies. It is read
    # until a copy this one names is in place, and it goes at the start of the next install rather
    # than during this one, so a reader is never left with neither.
    it "replaces the dictionary that was installed before, and removes it at the next install" do
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")
      FileUtils.mkdir_p(destination)
      FileUtils.touch(File.join(destination, "old.noun"))
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
                     "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")

      described_class.unpack(release, path, destination)

      expect(described_class::Pointer.live(destination)).not_to eq destination
      expect(File).to exist(File.join(described_class::Pointer.live(destination), "data.noun"))
      expect(File).to exist(File.join(destination, "old.noun"))

      described_class.unpack(release, path, destination)

      expect(File).not_to exist(File.join(destination, "old.noun"))
      expect(File).to exist(File.join(described_class::Pointer.live(destination), "data.noun"))
    end
  end

  describe "the digest an archive must have" do
    it "accepts the archive recorded for a release" do
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n")
      digest = Digest::SHA256.file(path).hexdigest

      expect(described_class.verify(path, digest)).to be true
    end

    # A dictionary that is not the one expected is refused rather than unpacked: a byte out of
    # place answers a lookup with another word, quietly.
    it "refuses another archive, naming both digests" do
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n")

      wrong = "0" * 64

      expect { described_class.verify(path, wrong) }
        .to raise_error(Words::BadWordnetDataset,
                        /has the SHA-256 \h{64}, and the archive this version expects has #{wrong}/)
    end

    it "installs nothing from an archive that fails it" do
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n")

      with_data_dir(@data_dir) do
        expect { described_class.install("princeton-3.0", path) }
          .to raise_error(Words::BadWordnetDataset, /SHA-256/)
      end
      expect(File).not_to exist(File.join(@data_dir, "wordnet", "princeton-3.0"))
    end
  end

  # A dictionary is 12 MB, so a second ask for one that is already installed answers without
  # fetching it again.
  it "does not fetch a dictionary that is already installed" do
    release = described_class::RELEASES.fetch("princeton-3.0")
    destination = File.join(@data_dir, "wordnet", "princeton-3.0")
    FileUtils.mkdir_p(destination)
    Words::Data::Archive::REQUIRED_FILES.each { |name| FileUtils.touch(File.join(destination, name)) }
    File.write(File.join(destination, Words::Data::NOTICE_FILE), "Archive SHA-256: #{release.sha256}\n")

    with_data_dir(@data_dir) do
      allow(Net::HTTP).to receive(:start) { raise "the archive was fetched again" }

      expect(described_class.install("princeton-3.0")).to eq destination
    end
  end

  # A dictionary that has lost a file is one the library cannot read: it counts as not installed, so
  # an install fetches it again rather than leaving a reader to trip over the gap.
  it "installs a dictionary again when a file it is read from has gone" do
    release = described_class::RELEASES.fetch("princeton-3.0")
    destination = File.join(@data_dir, "wordnet", "princeton-3.0")
    FileUtils.mkdir_p(destination)
    Words::Data::Archive::REQUIRED_FILES.each { |name| FileUtils.touch(File.join(destination, name)) }
    File.write(File.join(destination, Words::Data::NOTICE_FILE), "Archive SHA-256: #{release.sha256}\n")

    with_data_dir(@data_dir) do
      expect(described_class.installed?(release)).to be true
    end

    FileUtils.rm(File.join(destination, "index.verb"))

    with_data_dir(@data_dir) do
      expect(described_class.installed?(release)).to be false
    end
  end

  it "refuses the name of a dictionary it does not fetch" do
    expect { described_class.install("princeton-9.9") }
      .to raise_error(Words::BadWordnetDataset, /there is no dictionary called princeton-9.9.*princeton-3.0/)
  end

  it "fetches the archive it names, and reads the dictionary out of it", :slow do
    with_data_dir(@data_dir) do
      destination = described_class.install("princeton-3.0")
      wordnet = Words::Wordnet.new(:pure, destination)

      expect(wordnet.wordnet_connection.edition).to eq :princeton_30
      expect(wordnet.find("bat").nouns.first.gloss).to start_with "nocturnal mouselike mammal"
      expect(File).to exist(File.join(destination, Words::Data::LICENCE_FILE))
    end
  end
end
