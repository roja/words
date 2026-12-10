# frozen_string_literal: true

require "tmpdir"

# The cache directory is a directory the gem writes into, and it can be one another account can write
# into too: WORDS_CACHE_DIR and XDG_CACHE_HOME both name it, and a shared host points them at
# somewhere more than one program uses. A copy is written to a name of its own and then moved over
# the one it replaces, so a link planted at that name would be followed, and a file elsewhere would
# be overwritten with a cache. Each writer makes its file exclusively instead, as the downloader does.
RSpec.describe "a copy written into a cache directory" do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }

  around do |example|
    Dir.mktmpdir("words-cache-spec") do |cache|
      @cache = cache
      @original = ENV.fetch("WORDS_CACHE_DIR", nil)
      ENV["WORDS_CACHE_DIR"] = cache
      example.run
    ensure
      ENV["WORDS_CACHE_DIR"] = @original
    end
  end

  # A file of the caller's own, and a link to it planted where a writer would put its copy.
  def plant(victim_name, at)
    victim = File.join(@cache, victim_name)
    File.write(victim, "precious\n")
    File.symlink(victim, at)
    victim
  end

  it "does not write through a link planted at the name a lookup index is written to" do
    path = File.join(@cache, "#{Words::IndexCache.fingerprint(fixture)}.index.json")
    victim = plant("precious", Words::IndexCache.temporary_path(path))

    Words::DictionaryIndex.open(fixture)

    expect(File.read(victim)).to eq "precious\n"
    expect(File.exist?(path)).to be false
  end

  it "does not write through a link planted at the name a sense table is written to" do
    path = File.join(@cache, "sense-#{Words::SenseTable.directory_digest(fixture)}.bin")
    victim = plant("precious", Words::IndexCache.temporary_path(path))

    Words::SenseTable.open(fixture)

    expect(File.read(victim)).to eq "precious\n"
    expect(File.exist?(path)).to be false
  end

  # A link at the copy's own name is the other half of it: the copy is moved over that name, which
  # replaces the link rather than writing through it, and the file it pointed at is left alone.
  it "replaces a link at the copy's own name rather than writing through it" do
    path = File.join(@cache, "#{Words::IndexCache.fingerprint(fixture)}.index.json")
    victim = plant("precious", path)

    Words::DictionaryIndex.open(fixture)

    expect(File.read(victim)).to eq "precious\n"
    expect(File.symlink?(path)).to be false
  end
end
