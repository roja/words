# frozen_string_literal: true

require "stringio"

# `bin/build_wordnet` built a dataset in 2010, and a program's install notes or a script of its own may
# still call it. Nothing needs building now, so the command is kept as the smallest thing that does
# what it was used for: it fetches a dictionary, and says in one line what it did.
RSpec.describe Words::BuildWordnet do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }

  def run(*arguments)
    described_class.run(arguments, out: out, err: err)
  end

  around do |example|
    Dir.mktmpdir("words-build-wordnet-spec") do |directory|
      @data_dir = directory
      example.run
    end
  end

  def with_data_dir(value)
    original = ENV.fetch("WORDS_DATA_DIR", nil)
    ENV["WORDS_DATA_DIR"] = value
    yield
  ensure
    ENV["WORDS_DATA_DIR"] = original
  end

  # What the 2010 command was called with when a dictionary was already on the machine: it named the
  # directory and built a dataset from it. The directory is the whole answer now, so the line says
  # which edition was found there and that nothing is left to build.
  it "reads the dictionary it is pointed at, and says nothing needed building" do
    expect(run("-w", fixture)).to eq 0
    expect(out.string.strip).to eq(
      "words: read Princeton WordNet 3.0 in #{fixture}; nothing to build, a lookup reads the " \
      "dictionary's own files"
    )
    expect(err.string).to be_empty
  end

  # The fault this command exists to report: a path that holds no readable dictionary. It is refused
  # rather than reported as a success, and the line names the path so a person can look at it.
  it "refuses a directory that holds no dictionary this version reads" do
    Dir.mktmpdir("words-not-a-dictionary") do |empty|
      expect(run("-w", empty)).to eq 1
      expect(err.string).to include(empty)
      expect(out.string).to be_empty
    end
  end

  # The other shape `-w` took was a path to a dictionary, and a program that keeps the archive it
  # downloads may name one: a file is installed from, and a file that is not the archive this version
  # fetches is refused by its digest rather than unpacked over the dictionary that is there.
  it "refuses an archive that is not the one it expects" do
    path = File.join(@data_dir, "not-wordnet.tar.gz")
    File.write(path, "not an archive this version fetches")

    expect(run("-w", path)).to eq 1
    expect(err.string).not_to be_empty
  end

  # A script of 2010 may pass a flag for the Tokyo dataset or its evocations. Those are gone and
  # nothing replaces them, so the flag is accepted, said to be nothing, and the rest of the call goes
  # on rather than the script failing on an option nothing answers.
  it "accepts the flags for a dataset that is no longer built" do
    expect(run("-q", "-t", "-w", fixture)).to eq 0
    expect(out.string).to include("nothing to build")
    expect(err.string).to be_empty
  end

  it "prints the shapes it takes, and what it does now" do
    expect(run("--help")).to eq 0
    expect(out.string).to include("build_wordnet")
    expect(out.string).to include("words data install")
  end

  # An option nothing answers is a mistake in the call rather than a difference between versions, so
  # it is refused with the usage rather than ignored.
  it "refuses an option it has never taken" do
    expect(run("--no-such-thing")).to eq 2
    expect(err.string).to include("--no-such-thing")
  end

  # The command is in the gem as an executable: a program that calls it has no checkout to run it
  # from, so the file, its shebang and its place in the gem's executables are what make it reachable
  # at all. The mode is asked only where a machine obeys one: Windows has no permission bit for it to
  # carry, and git records 100755 for the clone that has.
  it "ships as an executable in a file of its own" do
    path = File.expand_path("../bin/build_wordnet", __dir__)

    expect(File).to exist(path)
    expect(File.read(path).lines.first).to start_with("#!")
    expect(File.executable?(path)).to be true unless Gem.win_platform?
  end
end
