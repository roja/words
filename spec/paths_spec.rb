# frozen_string_literal: true

# Where the gem keeps a dictionary and its index unless the user says otherwise, which the README
# names: a default that moves is a claim broken for everyone who relied on it.
RSpec.describe "the directories the gem uses by default" do
  # A home directory of our own, so that the defaults are read from what the environment names.
  around do |example|
    home = Dir.mktmpdir("words-home")
    names = %w[HOME XDG_DATA_HOME XDG_CACHE_HOME WORDS_DATA_DIR WORDS_CACHE_DIR LOCALAPPDATA]
    kept = names.to_h { |name| [name, ENV.fetch(name, nil)] }
    names.each { |name| ENV.delete(name) }
    ENV["HOME"] = home
    example.run
  ensure
    kept.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
    FileUtils.remove_entry(home) if home && File.directory?(home)
  end

  # A system that keeps a program's data somewhere else is asked about separately, below: these are
  # the defaults of a system that follows the XDG directories.
  before { allow(Words::Data).to receive(:windows?).and_return(false) }

  it "keeps a fetched dictionary under ~/.local/share/words" do
    expect(Words::Data.home).to eq File.join(ENV.fetch("HOME"), ".local", "share", "words")
  end

  it "keeps the lookup index under ~/.cache/words" do
    expect(Words::IndexCache.default_dir).to eq File.join(ENV.fetch("HOME"), ".cache", "words")
  end

  # The XDG variables are what a Linux desktop sets, so a gem that ignored them would write outside
  # the directory a user's other programs share.
  it "keeps both under the XDG directories when they are set" do
    ENV["XDG_DATA_HOME"] = "/tmp/xdg-data"
    ENV["XDG_CACHE_HOME"] = "/tmp/xdg-cache"

    expect(Words::Data.home).to eq "/tmp/xdg-data/words"
    expect(Words::IndexCache.default_dir).to eq "/tmp/xdg-cache/words"
  end

  it "keeps neither when the variables name nothing" do
    ENV["WORDS_DATA_DIR"] = ""
    ENV["WORDS_CACHE_DIR"] = ""

    expect(Words::Data.home).to be_nil
    expect(Words::IndexCache.default_dir).to be_nil
  end

  # Windows keeps a program's own data outside the user's profile, in %LOCALAPPDATA%, and a gem
  # that wrote to ~/.local/share there would write into a directory nothing else reads.
  it "keeps a fetched dictionary under the local application data on Windows" do
    ENV["LOCALAPPDATA"] = "/tmp/localappdata"
    allow(Words::Data).to receive(:windows?).and_return(true)

    expect(Words::Data.home).to eq "/tmp/localappdata/words"
  end

  # The Homebrew formula installs WordNet 3.1 now, and under a prefix of its own on Apple Silicon,
  # so a machine that has it there is a machine with a dictionary rather than one without.
  it "looks in the directories the Homebrew formula installs in" do
    expect(Words::DEFAULT_WORDNET_LOCATIONS)
      .to include("/opt/homebrew/Cellar/wordnet/3.1/", "/usr/local/Cellar/wordnet/3.1/")
  end

  it "keeps both where the user names a directory" do
    ENV["WORDS_DATA_DIR"] = "/tmp/words-data"
    ENV["WORDS_CACHE_DIR"] = "/tmp/words-cache"

    expect(Words::Data.home).to eq "/tmp/words-data"
    expect(Words::IndexCache.default_dir).to eq "/tmp/words-cache"
  end

  # A desktop sets the variable to nothing rather than to a directory often enough that a gem
  # which took the empty value would keep its dictionary in a directory named after nothing.
  it "keeps a fetched dictionary under the home directory when the XDG variable names nothing" do
    ENV["XDG_DATA_HOME"] = ""

    expect(Words::Data.home).to eq File.join(ENV.fetch("HOME"), ".local", "share", "words")
  end

  # A machine can have no home directory at all, and one that answered a path there would fail on
  # the first write rather than say there is nowhere to keep a dictionary.
  it "keeps none when there is no home directory" do
    allow(Dir).to receive(:home).and_raise(ArgumentError, "no home directory for this account")

    expect(Words::Data.home).to be_nil
  end

  # The local application data belongs to Windows, and a variable left set on a system that keeps a
  # program's data in the profile would move the dictionary out of it.
  it "ignores the local application data on a system that keeps data in the profile" do
    ENV["LOCALAPPDATA"] = "/tmp/localappdata"

    expect(Words::Data.home).to eq File.join(ENV.fetch("HOME"), ".local", "share", "words")
  end

  # Windows keeps a program's own data in the local application data when the variable names one,
  # and in the XDG data directory when it names nothing, rather than in a directory whose name is
  # the empty string.
  it "follows the XDG variables on Windows when there is no local application data" do
    ENV["XDG_DATA_HOME"] = "/tmp/xdg-data"
    allow(Words::Data).to receive(:windows?).and_return(true)

    expect(Words::Data.home).to eq "/tmp/xdg-data/words"
  end

  # What makes a system Windows here is the separator the platform sets, which is the one thing
  # only Windows has: a system without it does not keep a program's data outside the profile.
  it "reads the platform's own separator to say whether this is Windows" do
    allow(Words::Data).to receive(:windows?).and_call_original
    stub_const("File::ALT_SEPARATOR", nil)
    expect(Words::Data.windows?).to be false

    stub_const("File::ALT_SEPARATOR", "\\")
    expect(Words::Data.windows?).to be true
  end
end
