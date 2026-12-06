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
