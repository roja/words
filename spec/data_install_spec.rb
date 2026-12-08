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

  # A download asks the network for the address the release records and for nothing else. Another
  # host, another port, or a connection that is not the one whose certificate was checked would
  # fetch something other than the archive, and the digest would be all that stood between it and
  # a reader.
  describe "what a download asks the network for" do
    # A machine's own proxy variables would decide the arguments the connection is opened with, so
    # these are read as a machine that names none and then as ones that do.
    def with_proxy_variables(values)
      keys = %w[https_proxy HTTPS_PROXY http_proxy HTTP_PROXY all_proxy ALL_PROXY no_proxy NO_PROXY]
      original = keys.to_h { |key| [key, ENV.fetch(key, nil)] }
      keys.each { |key| ENV.delete(key) }
      values.each { |key, value| ENV[key] = value }
      yield
    ensure
      keys.each { |key| original[key].nil? ? ENV.delete(key) : ENV[key] = original[key] }
    end

    # A proxy address, built rather than written out: the reserved names under .example cannot be
    # anyone's proxy, and the address of one is not something this repository should hold.
    def proxy_url(host, port)
      URI::HTTP.build(host: host, port: port).to_s
    end

    def fetch_asking(path = File.join(@data_dir, "fetched.tar.gz"))
      response = answer_with(File.binread(archive))
      http = instance_double(Net::HTTP)
      allow(Net::HTTP).to receive(:start).and_yield(http)
      allow(http).to receive(:request) { |_request, &block| block.call(response) }

      Words::Data::Fetch.to(release, path)
    end

    it "asks the release's own host and port over TLS, for its own path" do
      asked = []
      # The archive is written once and the bytes that answer the request are those: an archive is a
      # gzip stream, and writing it again stamps it with the second it was written in.
      served = File.binread(archive)
      response = answer_with(served)
      http = instance_double(Net::HTTP)
      allow(Net::HTTP).to receive(:start).and_yield(http)
      allow(http).to receive(:request) do |request, &block|
        asked << request
        block.call(response)
      end

      path = File.join(@data_dir, "fetched.tar.gz")
      with_proxy_variables({}) { expect(Words::Data::Fetch.to(release, path)).to eq path }

      expect(Net::HTTP).to have_received(:start)
        .with("wordnetcode.princeton.edu", 443, nil, nil, nil, nil, use_ssl: true)
      expect(asked.map(&:class)).to eq [Net::HTTP::Get]
      expect(asked.map(&:path)).to eq ["/3.0/WordNet-3.0.tar.gz"]
      expect(File.binread(path)).to eq served
    end

    # The complaint a machine without a network is given names the variables it can set, so the
    # download has to read the one it names for a TLS address.
    it "reaches the network through the proxy named for a TLS address" do
      with_proxy_variables({ "HTTPS_PROXY" => proxy_url("proxy.example", 3128) }) { fetch_asking }

      expect(Net::HTTP).to have_received(:start)
        .with("wordnetcode.princeton.edu", 443, "proxy.example", 3128, nil, nil, use_ssl: true)
    end

    it "keeps reaching it through the one it read before, where that is all a machine names" do
      with_proxy_variables({ "http_proxy" => "proxy.example:8080" }) { fetch_asking }

      expect(Net::HTTP).to have_received(:start)
        .with("wordnetcode.princeton.edu", 443, "proxy.example", 8080, nil, nil, use_ssl: true)
    end

    it "reads the scheme's own variable before the one that names a proxy for every scheme" do
      with_proxy_variables({ "all_proxy" => proxy_url("every.example", 1080),
                             "https_proxy" => proxy_url("tls.example", 8443) }) { fetch_asking }

      expect(Net::HTTP).to have_received(:start)
        .with("wordnetcode.princeton.edu", 443, "tls.example", 8443, nil, nil, use_ssl: true)
    end

    # A machine that reaches some hosts directly says so, and a proxy named beside it is for the
    # others: the address it names is fetched without one, whatever variables name a proxy.
    it "reaches the address directly where the machine names it in no_proxy" do
      with_proxy_variables({ "https_proxy" => proxy_url("proxy.example", 3128),
                             "http_proxy" => proxy_url("proxy.example", 3128),
                             "no_proxy" => "wordnetcode.princeton.edu" }) { fetch_asking }

      expect(Net::HTTP).to have_received(:start)
        .with("wordnetcode.princeton.edu", 443, nil, nil, nil, nil, use_ssl: true)
    end

    # The file a download is written to holds an archive a dictionary is read from, and it lies in a
    # directory a run leaves behind for no longer than it takes to unpack: it is this account's
    # alone while it is there.
    it "writes the archive readable by this account alone" do
      skip "no permission bits on Windows" if Gem.win_platform?

      answer_with(File.binread(archive))
      path = File.join(@data_dir, "fetched.tar.gz")

      Words::Data::Fetch.to(release, path)

      expect(File.stat(path).mode & 0o777).to eq 0o600
    end

    # A server may answer with the path it leads to rather than the whole address, and a redirect
    # read against nothing would name a path with no host to ask.
    it "follows a redirect that names only a path, against the address that gave it" do
      asked = []
      http = instance_double(Net::HTTP)
      allow(Net::HTTP).to receive(:start) do |host, port, use_ssl:, &block|
        asked << [host, port, use_ssl]
        block.call(http)
      end
      allow(http).to receive(:request) do |request, &block|
        asked << request.path
        block.call(asked.length == 2 ? redirect_to("/3.0/WordNet-3.0.tar.gz") : answer_with(File.binread(archive)))
      end

      path = File.join(@data_dir, "followed.tar.gz")
      Words::Data::Fetch.to(release, path)

      expect(asked).to eq [["wordnetcode.princeton.edu", 443, true], "/3.0/WordNet-3.0.tar.gz",
                           ["wordnetcode.princeton.edu", 443, true], "/3.0/WordNet-3.0.tar.gz"]
    end

    # What is refused is a redirect that would stop being verified, not every redirect that is not
    # served over TLS: an address that was never verified is no less verified by staying so.
    it "follows an unverified redirect from an address that was never verified either" do
      plain = Words::Data::Release.new(**release.to_h.merge(url: "http://wordnetcode.princeton.edu/3.0/WordNet-3.0.tar.gz"))
      answer_with(File.binread(archive))
      allow_http_to_answer_in_turn(redirect_to("http://wordnetcode.princeton.edu/3.0/WordNet-3.0.tar.gz.elsewhere"),
                                   answer_with(File.binread(archive)))

      path = File.join(@data_dir, "plain.tar.gz")
      expect(Words::Data::Fetch.to(plain, path)).to eq path
    end

    it "does not fetch an address it cannot name in its complaint" do
      allow(Net::HTTP).to receive(:start).and_raise(SocketError, "getaddrinfo: name or service not known")

      expect { Words::Data::Fetch.to(release, File.join(@data_dir, "nowhere.tar.gz")) }
        .to raise_error(Words::BadWordnetDataset) { |error| expect(error.message).to include("could not fetch #{release.url}: ") }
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

    # The largest archive this version reads is read: a dictionary that is exactly the size of the
    # ceiling is not one byte over it.
    it "keeps one that is exactly as long as the largest archive" do
      stub_const("Words::Data::Fetch::MAXIMUM_BYTES", 1024)
      answer_with("x" * 1024)

      path = File.join(@data_dir, "at-the-ceiling.tar.gz")
      expect(Words::Data::Fetch.to(release, path)).to eq path
      expect(File.size(path)).to eq 1024
    end

    # One byte past the ceiling is past it, and the complaint names the address that answered,
    # since a program that fetches from among several addresses has to know which one it was.
    it "refuses one a byte over it, naming the address that answered" do
      stub_const("Words::Data::Fetch::MAXIMUM_BYTES", 1024)
      answer_with("x" * 1025)

      expect { Words::Data::Fetch.to(release, File.join(@data_dir, "over.tar.gz")) }
        .to raise_error(Words::BadWordnetDataset) do |error|
        expect(error.message).to include("#{release.url} answered more than 1024 bytes")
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
      # A root account writes anywhere, so there is no such directory to make: a container running
      # the suite as root would see this fail for a reason that is not a fault in the gem.
      skip "root writes into a directory it may not" if Process.uid.zero?

      locked = File.join(@data_dir, "locked")
      FileUtils.mkdir_p(locked)
      File.chmod(0o500, locked)

      begin
        with_data_dir(File.join(locked, "words")) do
          expect { Words::Data.install("princeton-3.0", archive) }
            .to raise_error(Words::BadWordnetDataset,
                            /could not install a dictionary in #{Regexp.escape(File.join(locked, 'words', 'wordnet',
                                                                                         'princeton-3.0'))}/)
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

  # Windows refuses to replace a file that another handle has open, and a reader holds the pointer
  # open for the length of the read that names a copy. An install that moved the name while a read
  # was under way failed with a permission error and did not promote the copy it had unpacked, and
  # a read that arrived as the name was moved answered nothing at all. Both are refused for as long
  # as a handle is open rather than for good, so both are tried again for a moment.
  describe "a link planted where a data directory's writer puts its file" do
    # Two files in a data directory are written by name and then moved into place: the pointer that
    # names the copy a reader is given, and the choice of the release a user installed on purpose.
    # The directory can be one another account writes in, since WORDS_DATA_DIR names it, so both are
    # made exclusively: a link at that name is refused rather than written through, into a file
    # elsewhere. The cache directory's own writers were fixed for the same reason.
    def plant(at)
      victim = File.join(@data_dir, "precious")
      File.write(victim, "precious\n")
      FileUtils.mkdir_p(File.dirname(at))
      File.symlink(victim, at)
      victim
    end

    it "does not write through a link planted at the name the pointer is written to" do
      path = archive
      victim = plant(File.join(destination, "#{Words::Data::Pointer::FILE}.written"))

      with_data_dir(@data_dir) { Words::Data.install("princeton-3.0", path) }

      expect(File.read(victim)).to eq "precious\n"
      expect(File.symlink?(File.join(destination, "#{Words::Data::Pointer::FILE}.written"))).to be true
    end

    it "does not write through a link planted at the name the choice is written to" do
      path = archive
      victim = plant(File.join(@data_dir, "#{Words::Data::CHOICE_FILE}.#{Process.pid}"))

      with_data_dir(@data_dir) { Words::Data.install("princeton-3.0", path) }

      expect(File.read(victim)).to eq "precious\n"
    end
  end

  describe "a pointer another handle holds" do
    let(:changed) { archive(members.merge("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 beast\n")) }

    # Refuses the first move of the pointer, as a handle open for a read refuses it, and passes
    # every other rename through.
    def refuse_the_pointer_once(counter)
      allow(File).to receive(:rename).and_wrap_original do |original, *arguments|
        if File.basename(arguments.last) == Words::Data::Pointer::FILE && counter.empty?
          counter << 1
          raise Errno::EACCES, "another handle holds it"
        end

        original.call(*arguments)
      end
    end

    it "moves the name anyway, rather than failing the install" do
      path = archive
      refusals = []

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", path)
        allow(Words::Data).to receive(:windows?).and_return(true)
        refuse_the_pointer_once(refusals)

        Words::Data.install("princeton-3.0", changed)
      end

      expect(refusals.length).to eq 1
      expect(File.read(File.join(live, "data.noun"))).to eq "00000000 05 n 00 beast\n"
    end

    # A replace refused for good is not one to wait for, so the wait is short and it ends.
    it "gives up on a replace refused every time, naming the directory to write" do
      path = archive

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", path)
        allow(Words::Data).to receive(:windows?).and_return(true)
        allow(File).to receive(:rename).and_wrap_original do |original, *arguments|
          raise Errno::EACCES, "another handle holds it" if File.basename(arguments.last) == Words::Data::Pointer::FILE

          original.call(*arguments)
        end

        expect { Words::Data.install("princeton-3.0", changed) }
          .to raise_error(Words::BadWordnetDataset, /name a directory this account can write/i)
      end
    end

    it "names the copy it is given, rather than nothing, when a read is refused once" do
      path = archive

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", path)
        named = Words::Data::Pointer.name(destination)
        expect(named).not_to be_nil

        allow(Words::Data).to receive(:windows?).and_return(true)
        refusals = []
        allow(File).to receive(:read).and_wrap_original do |original, *arguments|
          if File.basename(arguments.first.to_s) == Words::Data::Pointer::FILE && refusals.empty?
            refusals << 1
            raise Errno::EACCES, "another handle holds it"
          end

          original.call(*arguments)
        end

        expect(Words::Data::Pointer.name(destination)).to eq named
        expect(refusals.length).to eq 1
      end
    end
  end

  # A machine with no network is told to fetch the archive somewhere else and name it to the code
  # that installs it. That path is the one an install takes a file from rather than the network, and
  # the digest check is the same one: every other example here passes the check, so this one is the
  # only one that reads it.
  describe "an archive named rather than fetched" do
    # The release, with the digest of the archive this example wrote: an archive of the dictionary
    # is thirty megabytes, and the digest is what an install compares a named file against.
    def release_recording(path, digest: Digest::SHA256.file(path).hexdigest)
      recorded = Words::Data::RELEASES.fetch("princeton-3.0").dup
      recorded.sha256 = digest
      recorded
    end

    it "installs the files it carries, checking it against the digest the release records" do
      path = archive
      recorded = release_recording(path)

      with_data_dir(@data_dir) do
        allow(Words::Data).to receive(:verify).and_call_original
        stub_const("Words::Data::RELEASES", { "princeton-3.0" => recorded })

        Words::Data.install("princeton-3.0", path)
      end

      expect(File.read(File.join(live, "data.noun"))).to eq members["WordNet-3.0/dict/data.noun"]
      expect(File.read(File.join(live, Words::Data::NOTICE_FILE))).to include recorded.sha256
    end

    # The same file, named against a digest it does not have: a named archive is not trusted for
    # being named, and the complaint names both digests. Every other example in this file passes the
    # check, so this one and the one above are the only two that read it.
    it "refuses one whose digest is not the one recorded, and installs nothing from it" do
      path = archive
      recorded = release_recording(path, digest: "0" * 64)

      with_data_dir(@data_dir) do
        allow(Words::Data).to receive(:verify).and_call_original
        stub_const("Words::Data::RELEASES", { "princeton-3.0" => recorded })

        expect { Words::Data.install("princeton-3.0", path) }
          .to raise_error(Words::BadWordnetDataset, /SHA-256/)
      end

      expect(File.exist?(File.join(destination, Words::Data::Pointer::FILE))).to be false
    end
  end

  describe "an archive of the wrong shape" do
    # An archive is written by someone else, and a member whose name climbs out of the directory it
    # unpacks into would be written wherever it pointed: it is passed over rather than followed.
    # A member whose name climbs out of the copy it is written into is passed over, wherever it
    # would land: the name is resolved against the copy, so what it climbs to is the release's
    # directory and the data directory above it rather than nothing at all.
    it "writes nothing outside the directory it unpacks into" do
      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0",
                            archive(members.merge("WordNet-3.0/dict/../../escaped" => "nothing\n")))
      end

      expect(Dir.glob(File.join(@data_dir, "**", "escaped"), File::FNM_DOTMATCH)).to be_empty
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

    # A copy is read from its own directory, which is where a lookup opens data.noun: a dictionary
    # whose data files sit in a directory below that is one no reader could open, so it is refused
    # rather than named as the copy to read. A member is kept at the place its name gives it, so
    # only the name at the top of the copy is one a dictionary is read from.
    it "refuses an archive whose data files sit in a directory below the copy" do
      path = archive("WordNet-3.0/dict/dbfiles/data.noun" => "00000000 05 n 00 animal\n",
                     "WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")

      with_data_dir(@data_dir) do
        expect { Words::Data.install("princeton-3.0", path) }
          .to raise_error(Words::BadWordnetDataset, /data\.noun/)
      end

      expect(File.exist?(File.join(destination, Words::Data::Pointer::FILE))).to be false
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

    # An archive named by the caller is the one to unpack, whatever is already installed: a program
    # installing a copy it has on disk is asking for that copy rather than for an answer about the
    # one there.
    it "installs a named archive again, though the dictionary is already there" do
      whole = Words::Data::Archive::REQUIRED_FILES.to_h { |name| ["WordNet-3.0/dict/#{name}", "00000000 05 n 00 animal\n"] }
                                                  .merge("WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")
      asked = write_archive_at(File.join(@data_dir, "beast.tar.gz"),
                               whole.merge("WordNet-3.0/dict/data.noun" => "00000000 05 n 00 beast\n"))

      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", write_archive_at(File.join(@data_dir, "animal.tar.gz"), whole))

        expect(Words::Data.install("princeton-3.0", asked)).to eq live
      end

      expect(File.read(File.join(live, "data.noun"))).to eq "00000000 05 n 00 beast\n"
    end

    # The copy an install answers with is the one a reader is given, which is the copy the pointer
    # names rather than the release's directory: a program that installs a dictionary uses this
    # answer to read it.
    it "answers the copy the pointer names, and fetches nothing for one already named" do
      whole = Words::Data::Archive::REQUIRED_FILES.to_h { |name| ["WordNet-3.0/dict/#{name}", "00000000 05 n 00 animal\n"] }
                                                  .merge("WordNet-3.0/LICENSE" => "WordNet Release 3.0\n")

      with_data_dir(@data_dir) do
        installed = Words::Data.install("princeton-3.0", write_archive_at(File.join(@data_dir, "whole.tar.gz"), whole))
        allow(Net::HTTP).to receive(:start) { raise "the archive was fetched again" }

        expect(Words::Data.install("princeton-3.0")).to eq installed
        expect(installed).to eq live
      end
    end
  end

  # The lock an install holds is a file beside the release's directory, and it is left in place
  # because it holds nothing: this account writes to it, and everyone can read that an install is
  # running here.
  describe "the lock an install holds" do
    it "leaves a lock file that this account writes and everyone reads" do
      skip "no permission bits on Windows" if Gem.win_platform?

      with_data_dir(@data_dir) { Words::Data.install("princeton-3.0", archive) }

      expect(File.stat("#{destination}.lock").mode & 0o777).to eq 0o644
    end
  end

  # `words data install` is a choice: from then on the dictionary it installed is read before a data
  # gem's, so the choice is recorded beside it. Asking for a dictionary that is already there is a
  # choice too, and is how a machine that installed one with an earlier version, which recorded
  # none, promotes it.
  describe "the choice an install records" do
    it "records the release it installed" do
      with_data_dir(@data_dir) do
        Words::Data.install("princeton-3.0", archive)

        expect(Words::Data.choice).to eq "princeton-3.0"
      end

      expect(File.read(File.join(@data_dir, Words::Data::CHOICE_FILE))).to eq "princeton-3.0\n"
    end

    it "records it again for a dictionary that is already installed" do
      FileUtils.mkdir_p(destination)
      Words::Data::Archive::REQUIRED_FILES.each { |name| FileUtils.touch(File.join(destination, name)) }
      File.write(File.join(destination, Words::Data::NOTICE_FILE), "Archive SHA-256: #{release.sha256}\n")

      with_data_dir(@data_dir) do
        allow(Net::HTTP).to receive(:start) { raise "the archive was fetched again" }
        Words::Data.install("princeton-3.0")

        expect(Words::Data.choice).to eq "princeton-3.0"
      end
    end
  end

  # A download is unpacked in a directory of its own, named for the release, so that two installs
  # at once never write the same archive and a directory left by a killed run can be told apart.
  describe "the directory a download is unpacked in" do
    it "names it after the release, and checks the archive against the digest the release records" do
      created = []
      checked = []
      allow(Words::Data).to receive(:verify) { |path, digest| checked << [path, digest] }

      with_data_dir(@data_dir) do
        watch_temporary_directories(created)
        answer_with(File.binread(archive))
        Words::Data.install("princeton-3.0")
      end

      expect(created.length).to eq 1
      expect(File.basename(created.first)).to start_with "words-princeton-3.0-"
      expect(checked.map(&:last)).to eq [release.sha256]
      # The archive keeps the name the release serves it by, so a refusal names a file of the type it
      # is: a dictionary is a tar.gz and the evocation release is a zip.
      expect(checked.map(&:first)).to eq [File.join(created.first, "WordNet-3.0.tar.gz")]
    end
  end

  # A machine that will not take the files is told which directory it refused, since a person
  # reading the complaint needs to know what to name instead.
end
