# frozen_string_literal: true

# A sense key is the name WordNet gives a sense: `mouse%1:05:00::` is the first noun sense of
# "mouse". Unlike a synset id, which names a byte offset in one edition's data file, a key survives
# from one edition to the next, which is why the sense-annotated corpora keep them. A key is read
# back to the synset it names here.
RSpec.describe "a sense looked up by its key" do
  # The fixture laid out at the offsets its synsets name, which is where a data file puts them.
  let(:fixture) { PaddedDictionary.for_fixture }
  let(:words) { Words::Wordnet.new(:pure, fixture) }

  after { words.close! }

  # The lines of the fixture's sense index, which is the whole of the index it ships.
  def fixture_lines
    path = File.expand_path("fixtures/wordnet/index.sense", __dir__)
    File.readlines(path, chomp: true).reject(&:empty?)
  end

  # The id the line of a sense index names: the letter of the part of speech the key's type digit
  # names, and the offset the line gives.
  def synset_id_of_line(line)
    key, offset, = line.split(" ")
    "#{Words::SenseIndex::LETTER_OF.fetch(Words::SenseIndex.pos_of(key))}#{offset}"
  end

  describe "on the fixture dictionary" do
    it "answers the synset the key names, and the lemma it names" do
      mouse = words.sense("mouse%1:05:00::")

      expect(mouse.synset_id).to eq "n02330245"
      expect(mouse.lemma).to eq "mouse"
      expect(mouse.words).to eq %w[mouse]
    end

    # A key's type digit names the part of speech, and the offset it carries is read in that part of
    # speech's data file: the same offset names another synset in each of them. A satellite
    # adjective's digit is the fifth, and it is answered under the adjectives, as a lookup answers
    # it.
    it "answers a key of each part of speech, a satellite's under the adjectives" do
      expect(words.sense("pound%1:23:10::").synset_id).to eq "n13720302"
      expect(words.sense("chase%2:38:00::").synset_id).to eq "v02001858"
      expect(words.sense("balmy%5:00:00:insane:00").synset_id).to eq "a02074929"
      expect(words.sense("quickly%4:02:02::").synset_id).to eq "r00105603"
    end

    it "answers the same synset as a word's own sense" do
      expect(words.sense("mouse%1:05:00::").synset_id)
        .to eq words.find("mouse").nouns.first.synset_id
    end

    it "reads a key in lower case, which is how every index writes one" do
      expect(words.sense("MOUSE%1:05:00::").synset_id).to eq "n02330245"
      expect(words.sense("MOUSE%1:05:00::").lemma).to eq "mouse"
    end

    # A key the index holds no line for is answered with nil, as a word the dictionary does not hold
    # is: a key that names no sense, a key whose fields are missing, a string that names no key at
    # all, and nothing.
    it "answers nil for a key the index holds no line for" do
      ["nonexistent%1:05:00::", "mouse%1:05:00", "garbage", ""].each do |key|
        expect(words.sense(key)).to be_nil, "#{key.inspect} answered a synset"
      end
    end

    it "answers the synset of every line of the index" do
      lines = fixture_lines

      expect(lines.length).to eq 122
      expect(lines.reject { |line| words.sense(line.split(" ").first)&.synset_id == synset_id_of_line(line) })
        .to be_empty
    end

    # What a synset writes is read back to it: every key of a sense the index holds names that
    # sense again.
    it "reads back every key a synset writes" do
      stray = fixture_lines.flat_map do |line|
        synset = words.sense(line.split(" ").first)
        next [] if synset.nil?

        synset.sense_keys.reject { |key| words.sense(key)&.synset_id == synset.synset_id }
      end

      expect(stray).to be_empty
    end
  end

  # A lemma is not always written in ASCII: Open English WordNet's export keeps an accented
  # character as it is, and the index is sorted by the bytes of its keys. A key holding one is
  # compared as the same bytes as the line it is looked for in.
  describe "a key holding a character outside ASCII" do
    # A copy of the fixture whose sense index holds a line for an accented lemma, pointing at a
    # synset the fixture already holds. The line is written where the index's byte order puts it,
    # so the key is found by the search as well as by the reading of an index out of order.
    def write_dictionary(directory, lines, sorted: true)
      FileUtils.cp_r("#{PaddedDictionary.for_fixture}/.", directory)
      lines = lines.sort_by(&:b) if sorted
      File.binwrite(File.join(directory, "index.sense"), lines.join)
    end

    it "answers the synset the line names" do
      Dir.mktmpdir("words-accented-key") do |directory|
        lines = fixture_lines.map { |line| "#{line}\n" }
        lines << "señor%1:05:00:: 02330245 1 0\n"
        write_dictionary(directory, lines)
        held = Words::Wordnet.new(:pure, directory)

        begin
          expect(held.sense("señor%1:05:00::").synset_id).to eq "n02330245"
          expect(held.sense("señor%1:05:00::").lemma).to eq "señor"
          expect(held.sense("SEÑOR%1:05:00::").synset_id).to eq "n02330245"
        ensure
          held.close!
        end
      end
    end

    # The same line left where the example finds it, after every line of an index in order, so the
    # index is read through rather than searched.
    it "answers the line of an index that is not in byte order" do
      Dir.mktmpdir("words-accented-key-unordered") do |directory|
        lines = fixture_lines.map { |line| "#{line}\n" }
        lines << "señor%1:05:00:: 02330245 1 0\n"
        write_dictionary(directory, lines, sorted: false)
        held = Words::Wordnet.new(:pure, directory)

        begin
          expect(held.sense("señor%1:05:00::").synset_id).to eq "n02330245"
        ensure
          held.close!
        end
      end
    end
  end

  describe "a dictionary that ships no sense index" do
    # A key names a line of a file the dictionary does not hold, which is a dictionary that can
    # answer no key at all rather than one that holds none of them.
    it "is refused by the name of the file it is missing, rather than answered key by key" do
      Dir.mktmpdir("words-without-sense-index") do |directory|
        FileUtils.cp_r("#{File.expand_path('fixtures/wordnet', __dir__)}/.", directory)
        FileUtils.rm(File.join(directory, "index.sense"))
        held = Words::Wordnet.new(:pure, directory)

        begin
          expect { held.sense("mouse%1:05:00::") }
            .to raise_error(Words::BadWordnetDataset, /index\.sense/)
        ensure
          held.close!
        end
      end
    end
  end

  # A satellite adjective's key names the adjective it hangs from and the lexical id of that
  # adjective's first lemma. The data file writes a lexical id in hexadecimal and the key in
  # decimal, so an id of `a` is written `10`. No edition holds a satellite whose head's first lemma
  # has an id above 09, so a dictionary is written for this example.
  describe "a satellite whose head's first lemma carries a lexical id above nine" do
    # Writes the dictionary the example reads: the fixture, and a head adjective with a satellite
    # hanging from it, each at the offset its line names. Answers the satellite's offset.
    def write_satellite_dictionary(directory)
      FileUtils.cp_r("#{PaddedDictionary.for_fixture}/.", directory)
      path = File.join(directory, "data.adj")
      head = File.size(path)
      satellite = head + head_line(head).bytesize

      append(path, head_line(head) + satellite_line(satellite, head))
      append(File.join(directory, "index.sense"), sense_line(satellite))
      satellite
    end

    # Appends to a file of the dictionary the bytes given, in binary mode: a text-mode write puts
    # a carriage return before every newline on Windows, which moves every line after the first
    # off the offset its id names.
    def append(path, text)
      File.open(path, "ab") { |file| file.write(text) }
    end

    # The head adjective's line, whose first lemma carries the lexical id the satellite's key names.
    def head_line(offset)
      synset_line(offset, "00 a 01 zesty a 000 | written for the example .")
    end

    # The satellite's line, which hangs from the head adjective.
    def satellite_line(offset, head)
      synset_line(offset, "00 s 01 zingy(p) 0 001 & #{format('%08d', head)} a 0000 | " \
                          "written for the example .")
    end

    # The line of the sense index that names the satellite's sense.
    def sense_line(offset)
      "zingy%5:00:00:zesty:10 #{format('%08d', offset)} 1 0\n"
    end

    # One line of a data file, at the offset its id names.
    def synset_line(offset, fields)
      "#{format('%08d', offset)} #{fields}\n"
    end

    it "writes the id in decimal, and reads the key back to the satellite" do
      Dir.mktmpdir("words-satellite-key") do |directory|
        satellite_id = "a#{format('%08d', write_satellite_dictionary(directory))}"
        held = Words::Wordnet.new(:pure, directory)

        begin
          expect(held.synset(satellite_id).sense_keys).to eq %w[zingy%5:00:00:zesty:10]
          expect(held.sense("zingy%5:00:00:zesty:10").synset_id).to eq satellite_id
          expect(held.sense("zingy%5:00:00:zesty:10").lemma).to eq "zingy"
        ensure
          held.close!
        end
      end
    end
  end

  # Opening a dictionary reads the files it read before, and the sense index is not one of them: a
  # key is looked for in it when a key is asked for, so an open costs what it did.
  describe "what an open reads" do
    # The fixture is laid out at the offsets its synsets name the first time it is asked for, which
    # reads and writes every file it holds: it is asked for here, before the reading is recorded.
    before { fixture }

    # An open reads its index files into a copy of its own when the copy is not there, so the
    # example takes its cache from an empty directory rather than the one a run keeps.
    around do |example|
      Dir.mktmpdir("words-sense-lookup-cache") do |cache|
        original = ENV.fetch("WORDS_CACHE_DIR", nil)
        ENV["WORDS_CACHE_DIR"] = cache
        example.run
      ensure
        ENV["WORDS_CACHE_DIR"] = original
      end
    end

    # The files a block reads, by their names.
    def files_read
      seen = []
      %i[open read readlines binread foreach].each do |name|
        allow(File).to receive(name).and_wrap_original do |original, *args, **kwargs, &block|
          seen << File.basename(args.first.to_s)
          original.call(*args, **kwargs, &block)
        end
      end
      yield
      seen
    end

    it "opens the index files a dictionary is read from, and not the sense index" do
      dictionary = nil
      at_open = files_read { dictionary = Words::Wordnet.new(:pure, fixture) }
      at_sense = files_read { dictionary.sense("mouse%1:05:00::") }

      expect(at_open).to include("index.noun", "index.verb", "index.adj", "index.adv")
      expect(at_open).not_to include("index.sense")
      expect(at_sense).to include("index.sense", "data.noun")
    ensure
      dictionary&.close!
    end

    it "answers a lookup as it did" do
      expect(words.find("mouse").synset_ids)
        .to eq %w[n02330245 n14289387 n10335563 n03793489 v01911888 v01212115]
    end
  end

  describe "on Princeton WordNet 3.0", :slow do
    let(:dataset) { RSpec.configuration.wordnet_dataset }
    let(:held) { Words::Wordnet.new(:pure, dataset) }

    before do
      skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
      skip "this dictionary is not Princeton WordNet 3.0" unless held.wordnet_connection.edition == :princeton_30
    end

    after { held.close! if dataset }

    it "answers the synset of a key the index writes" do
      expect(held.sense("ddc%1:06:00::").synset_id).to eq "n03190763"
      expect(held.sense("earth%1:15:00::").synset_id).to eq "n08562067"
    end

    # A key's lemma is read as a lookup spells one: a run of hyphens as one, and an underscore as a
    # space.
    it "answers the lemma a key names, as a lookup spells one" do
      expect(held.sense("3-d%1:09:00::").synset_id).to eq "n05939948"
      expect(held.sense("3-d%1:09:00::").lemma).to eq "3-d"
      expect(held.sense("jack_london%1:18:00::").lemma).to eq "jack london"
    end

    # The data line of that synset gives its lemma the lexical id 1, so the gem writes the key
    # ending 01, which no line of the index holds. The reference reader answers nil for it too.
    it "answers nil for the key a synset writes of a sense the index numbers another way" do
      expect(held.sense("ddc%1:06:01::")).to be_nil
    end
  end

  describe "on Open English WordNet 2025", :slow do
    let(:dataset) { RSpec.configuration.oewn_dataset }
    let(:held) { Words::Wordnet.new(:pure, dataset) }

    before do
      skip "no OEWN dictionary: set WORDS_OEWN to a directory of data files" unless dataset
      skip "this dictionary is not Open English WordNet 2025" unless held.wordnet_connection.edition == :oewn_2025
    end

    after { held.close! if dataset }

    # This edition's export writes a lemma's hyphens doubled and its apostrophe as `-apos-`, where
    # the keys the gem writes spell both plainly. A key is looked for in either spelling.
    it "answers a key in either of the two spellings the edition writes" do
      expect(held.sense("3-d%1:09:00::").synset_id).to eq "n05325079"
      expect(held.sense("3--d%1:09:00::").synset_id).to eq "n05325079"
      expect(held.sense("'hood%1:14:01::").synset_id).to eq "n07568727"
      expect(held.sense("-apos-hood%1:14:01::").synset_id).to eq "n07568727"
    end
  end
end
