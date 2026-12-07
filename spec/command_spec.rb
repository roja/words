# frozen_string_literal: true

require "stringio"

RSpec.describe Words::Command do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }

  def run(*arguments)
    described_class.run(arguments, out: out, err: err)
  end

  around do |example|
    Dir.mktmpdir("words-command-spec") do |directory|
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

  it "prints the version it is" do
    expect(run("--version")).to eq 0
    expect(out.string.strip).to eq Words::VERSION
  end

  # A program that stores synset ids needs to know which edition its answers came from, and an id
  # names a byte offset in one edition's data file: the edition is reported before anything is read.
  describe "the edition a lookup reads" do
    def dictionary_here(notice)
      dir = File.join(@data_dir, "wordnet", "princeton-3.0", "copy")
      FileUtils.mkdir_p(dir)
      FileUtils.cp_r("#{File.expand_path('fixtures/wordnet', __dir__)}/.", dir)
      notice_in(dir, notice)
      File.write(File.join(@data_dir, "wordnet", "princeton-3.0", Words::Data::Pointer::FILE), "copy\n")
      release = Words::Data::RELEASES.fetch("princeton-3.0")
      File.write(File.join(dir, Words::Data::NOTICE_FILE), "#{release.name}\n\nArchive SHA-256: #{release.sha256}\n")
      dir
    end

    # Rewrites the edition notice at the head of the index files, which is what tells one edition
    # from another.
    def notice_in(dir, notice)
      path = File.join(dir, "index.noun")
      lines = File.readlines(path)
      numbered = lines.each_index.select { |index| lines[index] =~ /\A\s+\d+ / }
      lines[numbered.first] = lines[numbered.first].sub(/\A(\s+\d+ )/, "\\1#{notice} ")
      File.write(path, lines.join)
    end

    around do |example|
      names = %w[WORDS_EDITION XDG_DATA_HOME]
      kept = names.to_h { |name| [name, ENV.fetch(name, nil)] }
      names.each { |name| ENV.delete(name) }
      example.run
    ensure
      kept.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
    end

    it "prints the edition and the directory a lookup reads" do
      dir = dictionary_here("Open English WordNet 2025")

      with_data_dir(@data_dir) { expect(run("edition")).to eq 0 }

      expect(out.string.strip).to eq "Open English WordNet 2025\t#{dir}"
    end

    it "says what to do when no dictionary is installed" do
      with_data_dir(@data_dir) { expect(run("edition")).to eq 1 }

      expect(err.string).to match(/no dictionary is installed.*words data install/m)
    end

    it "refuses a pin that no installed dictionary holds, rather than reading another edition" do
      dictionary_here("Princeton University WordNet 3.0")
      ENV["WORDS_EDITION"] = "oewn-2025"

      with_data_dir(@data_dir) { expect(run("edition")).to eq 1 }

      expect(err.string).to match(/Open English WordNet 2025.*no other edition is read/m)
    end

    it "lists each dictionary it fetches with the edition it holds" do
      dictionary_here("Princeton University WordNet 3.0")

      with_data_dir(@data_dir) { expect(run("data", "list")).to eq 0 }

      expect(out.string).to match(/^princeton-3\.0\tPrinceton WordNet 3\.0\tinstalled$/)
    end
  end

  it "prints where dictionaries are kept" do
    with_data_dir(@data_dir) do
      expect(run("data", "path")).to eq 0
    end
    expect(out.string.strip).to eq @data_dir
  end

  # An empty value is a deliberate choice, so the answer is a blank line rather than a directory
  # the gem will not use.
  it "prints nothing for a data directory named as empty" do
    with_data_dir("") do
      expect(run("data", "path")).to eq 0
    end
    expect(out.string.strip).to eq ""
  end

  it "prints the dictionaries it fetches" do
    expect(run("data", "list")).to eq 0
    expect(out.string).to include "princeton-3.0\tPrinceton WordNet 3.0"
  end

  it "answers for the name of a dictionary it does not fetch with a complaint and a status" do
    expect(run("data", "install", "princeton-9.9")).to eq 1
    expect(err.string).to include "there is no dictionary called princeton-9.9"
    expect(out.string).to be_empty
  end

  it "says what it can do when it is given no command" do
    expect(run).to eq 0
    expect(out.string).to include "words data install"
  end

  it "refuses a command it does not have" do
    expect(run("frobnicate")).to eq 2
    expect(err.string).to include "no such command: frobnicate"
  end

  it "refuses a data command it does not have" do
    expect(run("data", "frobnicate")).to eq 2
    expect(err.string).to include "words data: no such command: frobnicate"
  end
end
