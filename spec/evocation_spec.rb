# frozen_string_literal: true

require "digest"
require "fileutils"
require "tmpdir"
require "uri"

# The evocation release: a fetch, its digest, the two files it is read from, and the answer a sense
# gives from them. The archive here is a fixture with the real release's shape, so the check runs
# with no network and no download, and its members' contents are small enough to read in this file.
RSpec.describe "sense evocations" do

  # The member the install must not write: a further set of judgements this version does not read.
  let(:unread) { "mt_all.raw" }
  # What that member holds, which is nothing this version reads.
  let(:unread_member) { "a further set this version does not read\n" }

  around do |example|
    Dir.mktmpdir("words-evocation-spec") do |directory|
      @data_dir = directory
      with_data_dir(directory) { example.run }
    end
  end

  # The release's archive, written for the example with the real release's shape: two files of one
  # line a pair, the release's own terms, and a further set this version does not read.
  def archive
    @archive ||= ZipWriter.write(File.join(@data_dir, "evocation.zip"), {
                                   "evocation/release-0.4/controlled.synsets" => synsets,
                                   "evocation/release-0.4/controlled.standard" => scores,
                                   "evocation/release-0.4/README.TXT" => readme,
                                   "evocation/release-0.4/#{unread}" => "a further set this version does not read\n"
                                 })
  end

  def synsets
    "bat%1:05:00:: mouse%1:05:00::\n" \
      "bat%1:05:00:: bat%1:04:00::\n" \
      "mouse%1:05:00:: bat%1:05:00::\n"
  end

  def scores
    " -0.5 0.5 1.5\n 0.0 0.0\n -1.0 1.0 2.0 3.0\n"
  end

  def readme
    "Princeton Evocation Data 0.4\n\nA test release: the shape of the real one, with its usage statement.\n\n" \
      "Anyone can feel free to use these data; we only ask that you 1) don't pass it off as your own and\n" \
      "2) that if you publish something that uses these data please reference: Jordan Boyd-Graber.\n"
  end

  # The same release, rating one sense twenty-two times, so that the entry 0.4.6's example reached
  # by its index exists. A noun, four verbs and five adverbs among the destinations are what the
  # part-of-speech filter below is asked about.
  def long_synsets
    destinations = %w[animal%1:03:00:: bat%1:04:00:: bat%1:05:00:: bat%1:06:00:: bat%1:06:02::
                      bat%1:06:03:: dog%1:05:00:: dog%1:06:00:: dog%1:06:01:: dog%1:13:01::
                      dog%1:18:01:: dog%1:18:02:: mouse%1:05:00:: mouse%1:06:00:: mouse%1:26:00::
                      dog%2:38:00:: mouse%2:35:00:: mouse%2:38:00:: quickly%4:02:02::
                      quickly%4:02:00:: dog%1:18:00:: mouse%1:18:00::]

    destinations.map { |destination| "bat%1:05:00:: #{destination}\n" }.join
  end

  # One entry is scored twice as high as the rest, so an entry answered out of order is visible. It
  # is the twenty-first, which is the one 0.4.6's example reaches.
  def long_scores
    (([" 1.0 1.0\n"] * 20) + [" 2.0 2.0\n", " 1.0 1.0\n"]).join
  end

  def long_archive
    @long_archive ||= ZipWriter.write(File.join(@data_dir, "evocation-long.zip"), {
                                        "evocation/release-0.4/controlled.synsets" => long_synsets,
                                        "evocation/release-0.4/controlled.standard" => long_scores,
                                        "evocation/release-0.4/README.TXT" => readme,
                                        "evocation/release-0.4/#{unread}" => unread_member
                                      })
  end

  # Installs the longer release in the place the four-line one goes, with its own digest.
  def install_long
    long = long_archive
    release = fixture_release(sha256: Digest::SHA256.file(long).hexdigest)
    allow(Words::Data).to receive(:release).and_call_original
    allow(Words::Data).to receive(:release).with("evocation").and_return(release)
    Words::Data.install("evocation", long)
  end

  after { Words::Data::Evocation.instance_variable_set(:@for_directory, nil) }

  # Names the data directory for the example, and puts back whatever was named before.
  def with_data_dir(value)
    original = ENV.fetch("WORDS_DATA_DIR", nil)
    ENV["WORDS_DATA_DIR"] = value
    yield
  ensure
    ENV["WORDS_DATA_DIR"] = original
  end

  # The release as the fixture archive stands: the real one's shape, with the digest of this file,
  # so an install can be exercised without the download.
  def fixture_release(sha256: Digest::SHA256.file(archive).hexdigest)
    Words::Data::Release.new(
      name: "Princeton Evocation Data 0.4",
      url: URI::HTTP.build(host: "evocation.test", path: "/evocation.zip").to_s,
      sha256: sha256,
      directory: "evocation",
      archive_directory: "evocation/release-0.4",
      kind: :evocation,
      required_files: %w[controlled.synsets controlled.standard README.TXT],
      attribution: "A fixture of the shape the real release has."
    )
  end

  # Installs the fixture as the evocation release, and answers where it was installed.
  def install(release = fixture_release)
    allow(Words::Data).to receive(:release).and_call_original
    allow(Words::Data).to receive(:release).with("evocation").and_return(release)
    Words::Data.install("evocation", archive)
  end

  # One member of the archive as it stands, read the way the install reads it.
  def read_member(path, name)
    zip = Words::Data::Zip.new(path)
    zip.read(zip.entries.find { |entry| entry.name == name })
  end

  # A sense of the fixture dictionary, which is the sense the fixture release rates.
  def bat_sense(words)
    words.find("bat").nouns.first
  end

  describe "the fetch" do
    # A refusal names the file it read, so the name has to be the type the release is: this release is
    # a zip, and a message about a tar.gz would name a file nobody ever had.
    it "names the archive it fetches for the type it is, so a refusal names the file it read" do
      release = fixture_release
      allow(Words::Data).to receive(:release).and_call_original
      allow(Words::Data).to receive(:release).with("evocation").and_return(release)
      allow(Words::Data::Fetch).to receive(:to) { |_, path| File.binwrite(path, File.binread(archive)) }
      checked = []
      allow(Words::Data).to receive(:verify) { |path, digest| checked << [path, digest] }

      Words::Data.install("evocation")

      expect(File.basename(checked.first.first)).to eq "evocation.zip"
      expect(checked.first.last).to eq release.sha256
    end

    it "installs the release under its own directory, beside the dictionaries rather than among them" do
      directory = install

      expect(directory).to start_with(File.join(@data_dir, "evocation"))
      expect(Words::Data.installed?("evocation")).to be true
      # A search walks the dictionaries' directory, and this is not one of them.
      expect(Words::Data.directories).to all(satisfy { |path| !path.start_with?(File.join(@data_dir, "evocation")) })
    end

    # The digest is what says the archive is the release: one that is not is refused, and nothing is
    # unpacked from it.
    it "refuses an archive whose digest is not the recorded one, and installs nothing" do
      release = fixture_release(sha256: "0" * 64)

      expect { install(release) }.to raise_error(Words::BadWordnetDataset, /SHA-256/)
      expect(Words::Data.installed?("evocation")).to be false
    end

    # The release's own terms, carried as they were written: the usage statement is what the data is
    # read under, so a copy that is not byte for byte is not the notice that was granted.
    it "carries the release's own README byte for byte, and writes only the files it names" do
      directory = install
      written = File.join(directory, "README.TXT")
      archive_readme = read_member(archive, "evocation/release-0.4/README.TXT")

      expect(File.binread(written)).to eq archive_readme
      expect(File.read(written)).to include("don't pass it off as your own")
      expect(File.exist?(File.join(directory, unread))).to be false
      expect(Dir.children(directory).sort).to eq ["NOTICE.txt", "README.TXT", "controlled.standard",
                                                  "controlled.synsets"]
    end

    it "answers the notice it writes with what the copy came from" do
      notice = File.read(File.join(install, "NOTICE.txt"))

      expect(notice).to include(URI::HTTP.build(host: "evocation.test", path: "/evocation.zip").to_s)
      expect(notice).to include(Digest::SHA256.file(archive).hexdigest)
    end
  end

  describe "what a sense answers" do
    it "answers the pairs it is the source of, in the release's order, with the mean and median" do
      install
      words = Words::Wordnet.new(:pure, PaddedDictionary.for_fixture)
      evocations = bat_sense(words).evocations

      expect(evocations).to be_a(Words::Evocations)
      expect(evocations.size).to eq 2
      expect(evocations.destination_keys).to eq ["mouse%1:05:00::", "bat%1:04:00::"]
      # Three scores, -0.5 0.5 1.5: a mean of 0.5 and a median of 0.5. Two scores, 0.0 0.0. The
      # entry also answers the sense it points at, which is 0.4.6's `:destination`.
      expect(evocations.means).to eq [0.5, 0.0]
      expect(evocations.medians).to eq [0.5, 0.0]
      expect(evocations.first).to include(destination_key: "mouse%1:05:00::", mean: 0.5, median: 0.5)
      expect(evocations.first[:destination]).to be_a(Words::Synset)
      expect(evocations.first[:destination].synset_id).to eq "n02330245"
    ensure
      words&.close!
    end

    # Four scores, -1.0 1.0 2.0 3.0: an even count, so the median is the mean of the two middle ones.
    it "answers an even number of scores with the mean of the two middle ones" do
      install
      words = Words::Wordnet.new(:pure, PaddedDictionary.for_fixture)
      evocations = words.find("mouse").nouns.first.evocations

      expect(evocations.size).to eq 1
      expect(evocations.means).to eq [1.25]
      expect(evocations.medians).to eq [1.5]
    ensure
      words&.close!
    end

    # About a thousand senses are rated, so a sense the release passed over is not an error and is
    # not worth a warning on every call.
    it "answers nil, silently, for a sense the release did not rate" do
      install
      words = Words::Wordnet.new(:pure, PaddedDictionary.for_fixture)
      unrated = words.find("bat").nouns.last

      warnings = capture_warnings { expect(unrated.evocations).to be_nil }

      expect(warnings).to be_empty
    ensure
      words&.close!
    end

    it "answers nil and says once what to fetch when the release is not installed" do
      words = Words::Wordnet.new(:pure, PaddedDictionary.for_fixture)

      warnings = capture_warnings { expect(bat_sense(words).evocations).to be_nil }

      expect(words.evocations?).to be false
      expect(warnings.join).to match(/words data install evocation/)
      expect(warnings.join).to match(/#relations/)
    ensure
      words&.close!
    end

    it "says whether the release is installed" do
      expect(Words::Data::Evocation.installed?).to be false

      install

      expect(Words::Data::Evocation.installed?).to be true
    end
  end

  # The call 0.4.6's examples.rb made, as it wrote it: `evocations[20][:destination].words`. The
  # fixture dictionary holds no "broadcast", so the example runs over a sense of "bat" that the
  # release rates twenty-two times, in the shape the real release rates a thousand senses in.
  describe "the 0.4.6 example" do
    it "answers evocations[20][:destination].words, as 0.4.6's examples.rb wrote it" do
      install_long
      words = Words::Wordnet.new(:pure, PaddedDictionary.for_fixture)
      evocations = bat_sense(words).evocations

      expect(evocations.size).to eq 22
      expect(evocations[20][:destination]).to be_a(Words::Synset)
      expect(evocations[20][:destination].words).to eq ["dog"]
      # The keys 1.0 added are answered beside the one 0.4.6 reached for, on the same entry.
      expect(evocations[20]).to include(destination_key: "dog%1:18:00::", mean: 2.0, median: 2.0)
    ensure
      words&.close!
    end

    # The three methods 0.4.6 answered beside the entries, and the sentence its #to_s gave.
    it "answers destinations, destination_ids and the sentence 0.4.6 answered" do
      install_long
      words = Words::Wordnet.new(:pure, PaddedDictionary.for_fixture)
      source = bat_sense(words)
      evocations = source.evocations

      expect(evocations.destinations.length).to eq 22
      expect(evocations.destinations).to all(be_a(Words::Synset))
      expect(evocations.destination_ids.first).to eq "n00015388"
      expect(evocations.destination_ids(:verb)).to eq %w[v02001858 v01212115 v01911888]
      expect(evocations.destinations(:verb).map(&:synset_id)).to eq %w[v02001858 v01212115 v01911888]
      expect(evocations.destination_ids("r").length).to eq 2
      expect(evocations.to_s).to eq "22 evocations from the #{source}"
    ensure
      words&.close!
    end
  end

  describe "the reader" do
    # A copy of the release written by the example, so one line can be made unreadable at a time.
    def copy_with(synsets:, scores:)
      directory = File.join(@data_dir, "written")
      FileUtils.mkdir_p(directory)
      File.write(File.join(directory, "controlled.synsets"), synsets)
      File.write(File.join(directory, "controlled.standard"), scores)
      directory
    end

    it "reads a pair and its scores, rounded to the places the release records" do
      reader = Words::Data::Evocation.new(copy_with(synsets: "one%1:00:00:: two%1:00:00::\n",
                                                    scores: " 0.12345 0.12355\n"))

      expect(reader.entries("one%1:00:00::")).to eq [["two%1:00:00::", 0.1235, 0.1235]]
      expect(reader.pairs).to eq 1
    end

    # A line the format cannot hold is refused rather than answered as half a record: a pair needs
    # two sense keys, and a score has to be a number.
    it "refuses a line that is not a pair of sense keys, naming the line" do
      reader = Words::Data::Evocation.new(copy_with(synsets: "one%1:00:00:: two%1:00:00::\nthree\n",
                                                    scores: " 0.5 0.5\n 0.5 0.5\n"))

      expect { reader.entries("one%1:00:00::") }
        .to raise_error(Words::BadWordnetDataset, /controlled\.synsets line 2 cannot be read/)
    end

    it "refuses a score that is not a number, naming the line" do
      reader = Words::Data::Evocation.new(copy_with(synsets: "one%1:00:00:: two%1:00:00::\n",
                                                    scores: " 0.5 not-a-score\n"))

      expect { reader.entries("one%1:00:00::") }
        .to raise_error(Words::BadWordnetDataset, /controlled\.standard line 1 cannot be read/)
    end

    # The two files are one line a pair, so files of different lengths cannot be read together.
    it "refuses two files of different lengths, and says which has how many" do
      reader = Words::Data::Evocation.new(copy_with(synsets: "one%1:00:00:: two%1:00:00::\n",
                                                    scores: " 0.5 0.5\n 0.5 0.5\n"))

      expect { reader.entries("one%1:00:00::") }
        .to raise_error(Words::BadWordnetDataset, /holds 1 lines and controlled\.standard 2/)
    end
  end

  # The release's keys name one sense in either edition, which is why the figures do not depend on
  # which dictionary is read. Needs both dictionaries, so it runs where they are installed.
  describe "on both editions", :slow do
    it "answers the same figures for the same sense key on Open English WordNet" do
      skip "no OEWN dictionary: set WORDS_OEWN to a directory of data files" unless RSpec.configuration.oewn_dataset

      install
      words = Words::Wordnet.new(:pure, RSpec.configuration.oewn_dataset)
      evocations = words.find("bat").nouns.first.evocations

      expect(evocations&.destination_keys).to eq ["mouse%1:05:00::", "bat%1:04:00::"]
      expect(evocations&.means).to eq [0.5, 0.0]
    ensure
      words&.close!
    end
  end

end
