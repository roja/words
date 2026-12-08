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

  # The data gem installed under the directory given, as a machine installs it: the gemspec in the
  # specifications directory, and the edition already unpacked in the gem's own directory. The gem
  # path is stubbed to that directory so that the search reads what this example installed rather
  # than what the machine running the suite has.
  def data_gem_in(base, with_data: true)
    packed = File.join(base, "gems", "#{Words::Data::DataGem::NAME}-2025.1.0", "data")
    FileUtils.mkdir_p(packed) if with_data
    write_gemspec(base)
    allow(Gem).to receive(:path).and_return([base])
    packed
  end

  # The gemspec a machine keeps for an installed gem, which is where a search finds one: the gem's
  # own directory follows from it.
  def write_gemspec(base)
    name = Words::Data::DataGem::NAME
    FileUtils.mkdir_p(File.join(base, "specifications"))
    File.write(File.join(base, "specifications", "#{name}-2025.1.0.gemspec"),
               "Gem::Specification.new do |spec|\n  spec.name = \"#{name}\"\n  spec.version = \"2025.1.0\"\n" \
               "  spec.summary = \"a dictionary\"\n  spec.authors = [\"Roja\"]\n  spec.files = []\nend\n")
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

    # A pointer names a copy in the directory that holds it, and nothing else: one that climbs out
    # of it names a directory somewhere else, and a lookup follows a name only where the file that
    # wrote it had no way to point. That a directory of the same shape sits there makes no
    # difference, so an installed dictionary is never replaced by another one's files.
    it "passes over a pointer that names a directory outside the release's own" do
      release = described_class::RELEASES.fetch("princeton-3.0")
      edition = File.join(@data_dir, "wordnet", "princeton-3.0")
      FileUtils.mkdir_p(File.join(edition, "copy"))
      outside = File.join(@data_dir, "elsewhere")
      FileUtils.mkdir_p(outside)
      File.write(File.join(outside, "data.noun"), "00000000 05 n 00 another\n")
      File.write(File.join(edition, described_class::Pointer::FILE), "../elsewhere\n")

      with_data_dir(@data_dir) { expect(described_class.directory(release)).to eq edition }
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

    # A dictionary the user installed with `words data install` is a choice, and it stands: a data
    # gem installed afterwards does not take it away, so the same machine answers the same way before
    # and after that install. The choice is recorded beside the dictionary when it is installed.
    it "reads the dictionary a user installed before a data gem's edition" do
      installed = dictionary("princeton-3.0")
      File.write(File.join(@data_dir, Words::Data::CHOICE_FILE), "princeton-3.0\n")
      packed = data_gem_in(@data_dir)

      with_data_dir(@data_dir) { expect(described_class.directories.first).to eq installed }
      expect(described_class.directories).to include(packed)
    end

    it "searches the data directory alone when no data gem is installed" do
      dictionary("princeton-3.0")

      with_data_dir(@data_dir) do
        expect(described_class.directories.first).to eq File.join(@data_dir, "wordnet")
      end
    end

    it "finds a data gem's edition even when no data directory is named" do
      packed = data_gem_in(@data_dir)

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

    # The directory a release is kept in holds the copy its pointer names, and a reader is given
    # that copy rather than the directory holding it.
    it "searches a release through the copy its pointer names" do
      edition = File.join(@data_dir, "wordnet", "princeton-3.0")
      FileUtils.mkdir_p(File.join(edition, "copy"))
      FileUtils.touch(File.join(edition, "copy", "data.noun"))
      File.write(File.join(edition, described_class::Pointer::FILE), "copy\n")

      with_data_dir(@data_dir) do
        expect(described_class.directories).to include File.join(edition, "copy")
        expect(described_class.directories).not_to include edition
      end
    end

    # A release is found twice in the data directory, once by the name this version keeps it under
    # and once by the search that also finds what a user put there by hand, and a search that tried
    # it twice would read it twice.
    it "names each directory once, though a release is found by name and by the search" do
      path = dictionary("princeton-3.0")

      with_data_dir(@data_dir) do
        expect(described_class.directories.count(path)).to eq 1
        expect(described_class.directories).to eq described_class.directories.uniq
      end
    end

    # What a user put there by hand is tried after what this version keeps there, in the order the
    # names have, so that a machine with two of them answers the same way every run.
    it "tries the dictionaries it keeps before the ones placed by hand, in the order of their names" do
      dictionary("zzz-placed")
      dictionary("aaa-placed")

      with_data_dir(@data_dir) do
        expect(described_class.directories.last(2)).to eq [File.join(@data_dir, "wordnet", "aaa-placed"),
                                                           File.join(@data_dir, "wordnet", "zzz-placed")]
      end
    end

    # The order a directory lists its entries in is not an order, so the search orders them itself:
    # a machine whose file system answers another way still tries the same dictionary first.
    it "orders the dictionaries a user placed, whatever order the directory lists them in" do
      dictionary("aaa-placed")
      dictionary("zzz-placed")
      listed = Dir.glob(File.join(@data_dir, "wordnet", "*")).reverse
      allow(Dir).to receive(:glob).and_return(listed)

      with_data_dir(@data_dir) do
        expect(described_class.directories.last(2)).to eq [File.join(@data_dir, "wordnet", "aaa-placed"),
                                                           File.join(@data_dir, "wordnet", "zzz-placed")]
      end
    end

    # The search names the data directory and the copy of each release this version keeps there, and
    # nothing else: a directory a search would try and find no dictionary in is one it has no reason
    # to open.
    it "names the data directory and each release it keeps, and nothing else" do
      with_data_dir(@data_dir) do
        expect(described_class.directories).to eq [File.join(@data_dir, "wordnet"),
                                                   File.join(@data_dir, "wordnet", "princeton-3.0")]
      end
    end
  end

  describe "the edition a data gem carries" do
    it "answers the directory of a data gem that is installed" do
      packed = data_gem_in(@data_dir)

      expect(described_class::DataGem.directory).to eq packed
    end

    it "answers nothing when the data gem is not installed" do
      with_data_dir(@data_dir) { expect(described_class::DataGem.directory).to be_nil }
    end

    # A gem that is installed and unpacked by hand may hold no data directory at all, and a path
    # that is not there is one a search would try and fail to read.
    it "answers nothing when the gem is installed without its data" do
      data_gem_in(@data_dir, with_data: false)

      expect(described_class::DataGem.directory).to be_nil
    end

    # The gem is found through the gemspecs installed on this machine rather than through the set a
    # program loaded, which under Bundler is the bundle's alone: the same machine answers the same
    # way inside and outside a bundle.
    it "finds a gem installed beside the bundle, which the loaded set does not hold" do
      packed = data_gem_in(@data_dir)
      allow(Gem::Specification).to receive(:find_by_name).and_raise(Gem::LoadError, "not in this bundle")

      expect(described_class::DataGem.directory).to eq packed
    end

    # A bundle kept in a directory of its own replaces the set of gems Ruby reads with the bundle's:
    # `bundle config path vendor/bundle` makes those the only ones a program inside it can see, so a
    # data gem installed on the machine would be missed, and the same machine would answer with
    # another edition inside the bundle and outside it. The set the bundle replaced is read as well.
    it "finds a gem installed on the machine when a bundle's own path hides it" do
      packed = data_gem_in(@data_dir)
      allow(Gem).to receive(:path).and_return([File.join(@data_dir, "vendor", "bundle")])
      allow(::Bundler).to receive(:original_env)
        .and_return({ "GEM_HOME" => @data_dir, "GEM_PATH" => nil })

      expect(described_class::DataGem.directory).to eq packed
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

    # A copy is named after the archive it came from and a suffix no other run can make: two
    # installs never choose the same directory, and a person reading the destination can tell which
    # archive a copy holds without opening it.
    it "names the copy it writes after the archive it came from" do
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
                     "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")

      copy = described_class.unpack(release, path, destination)

      expect(File.basename(copy)).to match(/\A#{release.sha256[0, 8]}-[0-9a-f]{8}\z/)
      expect(described_class::Pointer.live(destination)).to eq copy
    end

    # A re-install removes what no reader can reach: the copies an earlier install left behind, and
    # the staging and backup directories of one that was killed. The copy the pointer names stays,
    # because a reader resolving the dictionary during this install is given it.
    it "removes what no reader can reach, and keeps the copy the pointer names" do
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")
      FileUtils.mkdir_p(File.join(destination, "stale-copy"))
      FileUtils.mkdir_p(File.join(destination, "kept-copy"))
      FileUtils.mkdir_p("#{destination}.new")
      FileUtils.mkdir_p("#{destination}.old")
      File.write(File.join(destination, described_class::Pointer::FILE), "kept-copy\n")
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
                     "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")

      copy = described_class.unpack(release, path, destination)

      expect(Dir.children(destination))
        .to contain_exactly(described_class::Pointer::FILE, "kept-copy", File.basename(copy))
      expect(File).not_to exist("#{destination}.new")
      expect(File).not_to exist("#{destination}.old")
    end

    # A copy nothing points at is one no reader can reach, and a run that fails after writing one
    # leaves the destination as it found it: a directory beside the pointer that nothing names is
    # what a later install would have to clean up.
    it "removes the copy it wrote when the pointer cannot be moved" do
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")
      path = archive("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
                     "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")
      allow(described_class::Pointer).to receive(:point_at).and_raise(Errno::EIO)

      expect { described_class.unpack(release, path, destination) }.to raise_error(Errno::EIO)
      expect(Dir.children(destination)).to be_empty
    end

    # The directory a copy is written into is empty: a run that was killed leaves one of the same
    # name behind, and what it wrote there is not part of the copy this run writes.
    it "empties a directory a killed run left, and makes the one it writes into" do
      stale = File.join(@data_dir, "stale-copy")
      FileUtils.mkdir_p(stale)
      File.write(File.join(stale, "half-written"), "x")

      path = described_class::Archive.new(release).empty_directory(stale)

      expect(path).to eq stale
      expect(File).to be_directory(stale)
      expect(Dir.children(stale)).to be_empty
    end

    # A real archive carries its directories as members of their own, and a directory is not a
    # file: it is passed over rather than read as one and written where a directory belongs.
    it "passes over the directory members a real archive carries" do
      path = File.join(@data_dir, "with-a-directory.tar.gz")
      File.open(path, "wb") do |file|
        Zlib::GzipWriter.wrap(file) do |gzip|
          Gem::Package::TarWriter.new(gzip) do |tar|
            tar.mkdir("WordNet-3.0/dict/dbfiles", 0o755)
            add_member(tar, "WordNet-3.0/dict/data.noun", "00000000 05 n 00 animal\n")
            add_member(tar, "WordNet-3.0/LICENSE", "WordNet Release 3.0\n")
          end
        end
      end
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")

      described_class.unpack(release, path, destination)

      expect(File.read(File.join(described_class::Pointer.live(destination), "data.noun")))
        .to eq "00000000 05 n 00 animal\n"
    end

    # A link is a member of an archive too, and it is not a file either: unpacking one writes
    # nothing, so a name a dictionary is read by never comes from a link that points elsewhere.
    it "passes over a member that is a link" do
      path = File.join(@data_dir, "with-a-link.tar.gz")
      File.open(path, "wb") do |file|
        Zlib::GzipWriter.wrap(file) do |gzip|
          Gem::Package::TarWriter.new(gzip) do |tar|
            add_member(tar, "WordNet-3.0/dict/data.noun", "00000000 05 n 00 animal\n")
            add_member(tar, "WordNet-3.0/LICENSE", "WordNet Release 3.0\n")
            tar.add_symlink("WordNet-3.0/dict/index.noun", "../../../index.sense", 0o777)
          end
        end
      end
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")

      copy = described_class.unpack(release, path, destination)

      expect(File).not_to exist(File.join(copy, "index.noun"))
      expect(File).to exist(File.join(copy, "data.noun"))
    end

    # A member is written where its name says, inside the copy and nowhere else. A name that
    # climbs out of the copy is passed over even when what it climbs to begins with the copy's own
    # name, which is a directory beside it rather than the copy.
    it "refuses a member that climbs to a name beside the copy" do
      allow(SecureRandom).to receive(:hex).and_return("deadbeef")
      beside = "#{release.sha256[0, 8]}-deadbeef-evil"
      path = File.join(@data_dir, "climbing.tar.gz")
      File.open(path, "wb") do |file|
        Zlib::GzipWriter.wrap(file) do |gzip|
          Gem::Package::TarWriter.new(gzip) do |tar|
            add_member(tar, "WordNet-3.0/dict/data.noun", "00000000 05 n 00 animal\n")
            add_member(tar, "WordNet-3.0/LICENSE", "WordNet Release 3.0\n")
            add_member(tar, "WordNet-3.0/dict/../#{beside}/planted", "nothing\n")
          end
        end
      end
      destination = File.join(@data_dir, "wordnet", "princeton-3.0")

      described_class.unpack(release, path, destination)

      expect(File).not_to exist(File.join(destination, beside))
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

  # The digest above is compared with an archive this suite built, and the address the release
  # records is stubbed everywhere else, so an address that stops serving, or one that serves a
  # rebuilt archive, would be found by a reader's first `words data install` rather than here. The
  # digest it is compared with is the release's own, so the example cannot drift from the product.
  # It is the nightly tier because it downloads the whole archive.
  describe "the archive the release's address serves", :nightly do
    it "has the digest the release records" do
      release = described_class::RELEASES.fetch("princeton-3.0")
      path = File.join(@data_dir, "WordNet-3.0.tar.gz")

      Words::Data::Fetch.to(release, path)

      expect(Digest::SHA256.file(path).hexdigest).to eq release.sha256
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

  # A program asks whether a dictionary is installed before it fetches one, and it has either the
  # name a release is kept under or the release itself.
  it "answers whether a dictionary is installed, by its name and by the release" do
    release = described_class::RELEASES.fetch("princeton-3.0")
    destination = File.join(@data_dir, "wordnet", "princeton-3.0")
    FileUtils.mkdir_p(destination)
    Words::Data::Archive::REQUIRED_FILES.each { |name| FileUtils.touch(File.join(destination, name)) }
    File.write(File.join(destination, Words::Data::NOTICE_FILE), "Archive SHA-256: #{release.sha256}\n")

    with_data_dir(@data_dir) do
      expect(described_class.installed?("princeton-3.0")).to be true
      expect(described_class.installed?(release)).to be true
    end
  end

  # The notice is what says which archive the copy came from, and a copy without it is one this
  # version cannot say it would have fetched: it counts as not installed rather than as installed
  # and unaccounted for.
  it "counts a dictionary without its notice as not installed" do
    release = described_class::RELEASES.fetch("princeton-3.0")
    destination = File.join(@data_dir, "wordnet", "princeton-3.0")
    FileUtils.mkdir_p(destination)
    Words::Data::Archive::REQUIRED_FILES.each { |name| FileUtils.touch(File.join(destination, name)) }
    File.write(File.join(destination, Words::Data::NOTICE_FILE), "Archive SHA-256: #{release.sha256}\n")
    FileUtils.rm(File.join(destination, Words::Data::NOTICE_FILE))

    with_data_dir(@data_dir) { expect(described_class.installed?(release)).to be false }
  end

  # The complaint names what this version does fetch, so that a person who mistyped a name reads
  # the ones that work rather than only that theirs did not.
  it "names every dictionary this version fetches when it refuses a name" do
    expect { described_class.release("princeton-9.9") }
      .to raise_error(Words::BadWordnetDataset,
                      "there is no dictionary called princeton-9.9. This version fetches: " \
                      "#{described_class::RELEASES.keys.join(', ')}.")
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
