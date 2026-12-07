# frozen_string_literal: true

require "stringio"

# Installing a dictionary is the one part of the gem that touches the network and the user's file
# system, so these examples feed it the failures a machine has: no network, a full disk, a
# directory it cannot write, a second install at the same moment, an archive of the wrong shape,
# and a file planted where the download would be written. None of them uses the network.
RSpec.describe "installing a dictionary" do
  around do |example|
    Dir.mktmpdir("words-install-spec") do |directory|
      @data_dir = directory
      example.run
    end
  end

  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  # The archives these examples write are not the dictionary itself, so the digest check has a test
  # of its own and these pass it.
  before { allow(Words::Data).to receive(:verify).and_return(true) }

  let(:release) { Words::Data::RELEASES.fetch("princeton-3.0") }
  # The directory the release is kept in. It holds the pointer, and the copies the pointer names.
  let(:destination) { File.join(@data_dir, "wordnet", "princeton-3.0") }
  let(:members) do
    { "WordNet-3.0/dict/data.noun" => "00000000 05 n 00 animal\n",
      "WordNet-3.0/dict/index.noun" => "animal n 1 1 @ 00000000\n",
      "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n" }
  end

  # The copy a reader is given in the release's directory these examples build: whatever the pointer
  # there names at that moment, resolved as a program resolves it but without going through
  # WORDS_DATA_DIR, so an example can ask after the temporary directory has been named and unset
  # again.
  def live
    Words::Data::Pointer.live(destination)
  end

  def with_data_dir(value)
    original = ENV.fetch("WORDS_DATA_DIR", nil)
    ENV["WORDS_DATA_DIR"] = value
    yield
  ensure
    ENV["WORDS_DATA_DIR"] = original
  end

  def archive(members = self.members)
    write_archive_at(File.join(@data_dir, "archive.tar.gz"), members)
  end

  # Records every temporary directory the install makes, so that an example can say it was gone.
  def watch_temporary_directories(into)
    allow(Dir).to receive(:mktmpdir).and_wrap_original do |original, *arguments, &block|
      original.call(*arguments) do |directory|
        into << directory
        block.call(directory)
      end
    end
  end

  # An answer from the network carrying the body given, as a successful reply does.
  def answer_with(body, code: 200)
    response = Net::HTTPResponse::CODE_TO_OBJ.fetch(code.to_s).new("1.1", code.to_s, "OK")
    allow(response).to receive(:read_body).and_yield(body)
    allow_http_to_answer(response)
    response
  end

  def allow_http_to_answer(response)
    allow_http_to_answer_in_turn(response)
  end

  # The answers the network gives, in the order it gives them: a redirect is one of them.
  def allow_http_to_answer_in_turn(*responses)
    http = instance_double(Net::HTTP)
    allow(Net::HTTP).to receive(:start).and_yield(http)
    allow(http).to receive(:request) { |_request, &block| block.call(responses.shift) }
  end

  # A reply that points at another address rather than carrying the archive.
  def redirect_to(location, code: 302)
    response = Net::HTTPResponse::CODE_TO_OBJ.fetch(code.to_s).new("1.1", code.to_s, "Found")
    allow(response).to receive(:[]).with("location").and_return(location)
    response
  end

  describe "a machine with no network" do
    it "says what to do about it in one line, and exits 1" do
      out = StringIO.new
      err = StringIO.new

      with_data_dir(@data_dir) do
        allow(Net::HTTP).to receive(:start).and_raise(SocketError, "getaddrinfo: name or service not known")

        expect(Words::Command.run(%w[data install], out: out, err: err)).to eq 1
      end

      expect(err.string.lines.length).to eq 1
      expect(err.string).to match(/could not fetch/)
      expect(err.string).to match(/proxy/)
      expect(err.string).to match(/Data\.install\(/)
    end

    it "raises the gem's own complaint rather than the socket's" do
      with_data_dir(@data_dir) do
        allow(Net::HTTP).to receive(:start).and_raise(Errno::ECONNREFUSED)

        expect { Words::Data.install("princeton-3.0") }
          .to raise_error(Words::BadWordnetDataset, /could not fetch .*ECONNREFUSED/)
      end
    end

    it "answers with the complaint the server gave, when the server refuses" do
      with_data_dir(@data_dir) do
        answer_with("", code: 404)

        expect { Words::Data.install("princeton-3.0") }
          .to raise_error(Words::BadWordnetDataset, /answered 404/)
      end
    end
  end

  # The address a release records is a GitHub release, which answers with a redirect, so a download
  # that did not follow one would never reach the archive at all.
  describe "a download that redirects" do
    it "follows the redirect to the archive" do
      location = "https://wordnetcode.princeton.edu/3.0/WordNet-3.0.tar.gz"
      allow_http_to_answer_in_turn(redirect_to(location), answer_with(File.binread(archive)))

      with_data_dir(@data_dir) do
        expect(Words::Data.install("princeton-3.0")).to eq live
      end

      expect(File.read(File.join(live, "data.noun"))).to eq members["WordNet-3.0/dict/data.noun"]
    end

    # The count a redirect limit names is the number of redirects followed, so five of them lead to
    # the archive rather than one short of it.
    it "follows five redirects to the archive" do
      allow_http_to_answer_in_turn(*Array.new(5) { redirect_to("#{release.url}.elsewhere") },
                                   answer_with(File.binread(archive)))

      with_data_dir(@data_dir) do
        expect(Words::Data.install("princeton-3.0")).to eq live
      end

      expect(File.read(File.join(live, "data.noun"))).to eq members["WordNet-3.0/dict/data.noun"]
    end

    # A dictionary is read once and trusted, so the connection it arrives over is part of what is
    # being trusted: a redirect that would stop being verified is refused rather than followed.
    it "refuses a redirect from an address read over TLS to one that would not be" do
      allow_http_to_answer_in_turn(redirect_to("http://wordnetcode.princeton.edu/3.0/WordNet-3.0.tar.gz"))

      with_data_dir(@data_dir) do
        expect { Words::Data.install("princeton-3.0") }
          .to raise_error(Words::BadWordnetDataset, /not served over TLS/)
      end
    end

    # A redirect that leads to another redirect and another is a server that never answers with
    # the archive: the download stops rather than following them for ever, and says how many
    # turns it took before it stopped.
    it "gives up after five redirects, naming the address" do
      allow_http_to_answer_in_turn(*Array.new(6) { redirect_to("#{release.url}.elsewhere") })

      with_data_dir(@data_dir) do
        expect { Words::Data.install("princeton-3.0") }
          .to raise_error(Words::BadWordnetDataset, /redirected more than 5 times/)
      end
    end
  end

  # The line that says what is being fetched is a claim about the run, so a dictionary that is
  # already installed is not said to be fetched: the command says where it is instead.
  describe "a dictionary already installed" do
    it "says where it is, and prints nothing about fetching it" do
      FileUtils.mkdir_p(destination)
      Words::Data::Archive::REQUIRED_FILES.each { |name| FileUtils.touch(File.join(destination, name)) }
      File.write(File.join(destination, Words::Data::NOTICE_FILE), "Archive SHA-256: #{release.sha256}\n")

      out = StringIO.new
      err = StringIO.new
      with_data_dir(@data_dir) do
        allow(Net::HTTP).to receive(:start) { raise "the archive was fetched again" }

        expect(Words::Command.run(%w[data install], out: out, err: err)).to eq 0
      end

      expect(out.string).not_to match(/fetching/)
      expect(out.string).to match(/already installed/)
      expect(err.string).to be_empty
    end
  end

  # Whatever answers at the address answers at the same address, so a reply can be of any size at
  # all: one longer than a dictionary can be is refused before it fills the disk.
  describe "a reply longer than a dictionary can be" do
    it "refuses it before it is all written" do
      stub_const("Words::Data::Fetch::MAXIMUM_BYTES", 1024)
      answer_with("x" * 2048)

      with_data_dir(@data_dir) do
        expect { Words::Data.install("princeton-3.0") }
          .to raise_error(Words::BadWordnetDataset, /more than 1024 bytes/)
      end
    end
  end

  describe "a disk that fills while the archive is written" do
    it "says which directory to give it, and leaves no part of the archive behind" do
      created = []

      with_data_dir(@data_dir) do
        response = answer_with("half an archive")
        allow(response).to receive(:read_body).and_raise(Errno::ENOSPC)
        watch_temporary_directories(created)

        expect { Words::Data.install("princeton-3.0") }
          .to raise_error(Words::BadWordnetDataset, /WORDS_DATA_DIR/)
      end

      expect(created.length).to eq 1
      expect(File).not_to exist(created.first)
    end
  end

  describe "a directory it cannot write" do
    it "says which directory to give it rather than printing a stack trace" do
      skip "no permission bits on Windows" if Gem.win_platform?

      locked = File.join(@data_dir, "locked")
      FileUtils.mkdir_p(locked)
      File.chmod(0o500, locked)

      begin
        with_data_dir(File.join(locked, "words")) do
          expect { Words::Data.install("princeton-3.0", archive) }
            .to raise_error(Words::BadWordnetDataset, /WORDS_DATA_DIR/)
        end
      ensure
        File.chmod(0o700, locked)
      end
    end
  end

  describe "the file a download is written to" do
    # A name a download writes to is made for it, and the file there is made exclusively: a link
    # planted at that name, pointing anywhere at all, is refused rather than written through.
    it "refuses a link planted at the name rather than writing through it" do
      body = File.binread(archive)
      victim = File.join(@data_dir, "precious")
      File.write(victim, "precious\n")
      planted = File.join(@data_dir, "download.tar.gz")
      File.symlink(victim, planted)
      answer_with(body)

      expect { Words::Data::Fetch.to(release, planted) }.to raise_error(Errno::EEXIST)
      expect(File.read(victim)).to eq "precious\n"
    end

    it "refuses a file that is already there, rather than writing over it" do
      body = File.binread(archive)
      planted = File.join(@data_dir, "download.tar.gz")
      File.write(planted, "not an archive\n")
      answer_with(body)

      expect { Words::Data::Fetch.to(release, planted) }.to raise_error(Errno::EEXIST)
      expect(File.read(planted)).to eq "not an archive\n"
    end

    it "is removed, with the directory that held it, when the archive is not the one expected" do
      created = []

      with_data_dir(@data_dir) do
        answer_with("half an archive")
        watch_temporary_directories(created)
        allow(Words::Data).to receive(:verify).and_raise(Words::BadWordnetDataset, "not the archive")

        expect { Words::Data.install("princeton-3.0") }.to raise_error(Words::BadWordnetDataset, /not the archive/)
      end

      expect(created.length).to eq 1
      expect(File).not_to exist(created.first)
    end
  end

  describe "two installs at the same moment" do
    it "unpacks one at a time, so the two never write into the same place at once" do
      path = archive
      spans = []

      with_data_dir(@data_dir) do
        allow(Words::Data).to receive(:unpack).and_wrap_original do |original, *arguments|
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          sleep 0.02
          result = original.call(*arguments)
          spans << [started, Process.clock_gettime(Process::CLOCK_MONOTONIC)]
          result
        end

        Array.new(2) { Thread.new { Words::Data.install("princeton-3.0", path) } }.each(&:join)
      end

      first, second = spans.sort_by(&:first)
      expect(spans.length).to eq 2
      expect(second.first).to be >= first.last
    end

    # A reader resolves the dictionary by reading the pointer, so at every system call in which a
    # re-install could move it, what it resolves has to be a whole copy. This is checked at each
    # rename rather than by sampling, so a window of microseconds is not one a run can miss.
    it "leaves a whole copy under the pointer at every rename of a re-install" do
      path = archive
      changed = archive(members.merge("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 beast\n"))
      gaps = []

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", path)
        allow(File).to receive(:rename).and_wrap_original do |original, *arguments|
          result = original.call(*arguments)
          resolved = Words::Data.directory(release)
          gaps << resolved unless File.exist?(File.join(resolved, "data.noun"))
          result
        end

        Words::Data.install("princeton-3.0", changed)
      end

      expect(gaps).to be_empty
      expect(File.read(File.join(live, "data.noun"))).to eq "00000000 05 n 00 beast\n"
    end

    it "both succeed, and the dictionary is whole afterwards" do
      path = archive

      with_data_dir(@data_dir) do
        results = Array.new(2) { Thread.new { Words::Data.install("princeton-3.0", path) } }.map(&:value)

        expect(results).to all(satisfy { |written| File.exist?(File.join(written, "data.noun")) })
      end

      expect(File.read(File.join(live, "data.noun"))).to eq members["WordNet-3.0/dict/data.noun"]
      copies = Dir.children(destination) - [Words::Data::Pointer::FILE]
      expect(copies).to all(satisfy { |name| File.exist?(File.join(destination, name, "data.noun")) })
      expect(copies).to include(Words::Data::Pointer.name(destination))
    end

    # A reader that resolves the dictionary while a re-install runs is given the copy it names at
    # that moment, which is whole: the copy a re-install replaces goes at the start of the next
    # install rather than during this one, so a reader is never left holding a directory that has
    # gone.
    it "never leaves the dictionary missing for a reader" do
      path = archive
      changed = archive(members.merge("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 beast\n"))

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", path)

        missing = 0
        reader = Thread.new do
          20.times do
            resolved = Words::Data.directory(release)
            missing += 1 unless File.exist?(File.join(resolved, "data.noun"))
            sleep 0.001
          end
        end
        Words::Data.install("princeton-3.0", changed)
        reader.join

        expect(missing).to eq 0
      end

      expect(File.read(File.join(live, "data.noun"))).to eq "00000000 05 n 00 beast\n"
    end
  end

  describe "an archive of the wrong shape" do
    # An archive is written by someone else, and a member whose name climbs out of the directory it
    # unpacks into would be written wherever it pointed: it is passed over rather than followed.
    it "writes nothing outside the directory it unpacks into" do
      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0",
                            archive(members.merge("WordNet-3.0/dict/../../escaped" => "nothing\n")))
      end

      expect(File).not_to exist(File.join(@data_dir, "escaped"))
      expect(File.read(File.join(live, "data.noun"))).to eq members["WordNet-3.0/dict/data.noun"]
    end

    it "unpacks a file that sits in a directory under the data directory" do
      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", archive(members.merge("WordNet-3.0/dict/dbfiles/noun.Tops" => "x\n")))
      end

      expect(File.read(File.join(live, "dbfiles", "noun.Tops"))).to eq "x\n"
    end

    it "refuses an archive that carries the licence and no data" do
      with_data_dir(@data_dir) do
        expect { Words::Data.install("princeton-3.0", archive("WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")) }
          .to raise_error(Words::BadWordnetDataset, /data\.noun/)
      end
    end

    it "refuses an archive that carries the data and no licence" do
      without_licence = members.reject { |name, _| name.end_with?("LICENSE") }

      with_data_dir(@data_dir) do
        expect { Words::Data.install("princeton-3.0", archive(without_licence)) }
          .to raise_error(Words::BadWordnetDataset, /LICENSE/)
      end
    end
  end

  describe "a dictionary that is installed" do
    it "is installed again when it has lost a file a dictionary needs" do
      path = archive

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", path)
        FileUtils.rm(File.join(live, "index.noun"))
        allow(Words::Data::Fetch).to receive(:to) { |_release, target| FileUtils.cp(path, target) }

        expect(Words::Data.install("princeton-3.0")).to eq live
      end

      expect(File).to exist(File.join(live, "index.noun"))
    end

    # The notice names the archive the copy came from, so a copy whose notice names another archive
    # is not the one this version would install: it is fetched again rather than trusted.
    it "is installed again when its notice names another archive" do
      complete = Words::Data::Archive::REQUIRED_FILES.to_h do |name|
        ["WordNet-3.0/dict/#{name}", "00000000 05 n 00 animal\n"]
      end

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0",
                            archive(complete.merge("WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")))
        notice = File.join(live, Words::Data::NOTICE_FILE)
        File.write(notice, "Archive SHA-256: #{'0' * 64}\n")
        allow(Words::Data::Fetch).to receive(:to) { raise "the archive was fetched again" }

        expect { Words::Data.install("princeton-3.0") }.to raise_error(/fetched again/)
      end
    end
  end
end
