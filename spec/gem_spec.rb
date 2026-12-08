# frozen_string_literal: true

require "open3"

# What the gem says about itself in its gemspec is a claim a user relies on when they install it, so
# each of these is checked against the file that ships rather than left to the description.
RSpec.describe "what the gem says about itself" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:specification) { Gem::Specification.load(File.join(root, "words.gemspec")) }

  it "needs no compiled extension, since the dictionary is read in Ruby" do
    expect(specification.extensions).to be_empty
    expect(Dir[File.join(root, "ext/**")]).to be_empty
  end

  it "needs nothing at runtime" do
    expect(specification.runtime_dependencies).to be_empty
  end

  it "is MIT licensed, and ships the licence it names" do
    expect(specification.license).to eq "MIT"
    expect(specification.files).to include "LICENSE"
    expect(File.read(File.join(root, "LICENSE"))).to start_with "Copyright"
  end

  # A version is what the source says. A variable in the environment of a build or of a program is
  # not a version: one left over on a machine would rename the gem it builds, and the number a
  # release ships under would be whatever the shell happened to hold.
  it "answers the version its source names, whatever the environment says" do
    path = File.expand_path("../lib", __dir__)
    # A process of its own, outside the bundler: the library is loaded again where it is required,
    # and the number it answers has to be the one the file holds.
    output, errors, status = Bundler.with_unbundled_env do
      Open3.capture3({ "WORDS_VERSION" => "banana" }, RbConfig.ruby, "-I", path, "-e",
                     'require "words"; puts Words::VERSION')
    end

    expect([status.success?, output.strip]).to eq([true, "1.0.0"]), errors
    expect(File.read(File.join(root, "lib", "words", "version.rb"))).not_to match(/ENV\[/)
  end

  it "names the Ruby version it needs, and the version is the one tested" do
    expect(specification.required_ruby_version.to_s).to eq ">= 3.1"
  end

  it "describes itself in a sentence and in a paragraph" do
    expect(specification.summary).to match(/WordNet/)
    expect(specification.description).to match(/WordNet/)
    expect(specification.summary.length).to be < specification.description.length
  end

  # The gem redistributes no dictionary: the licence of the data is Princeton's and the editions are
  # fetched by the user, so a data file in the gem's file list would be a licence fault as well as a
  # claim broken.
  it "ships no WordNet data" do
    expect(specification.files.grep(%r{\A(data|dict|wordnet)/})).to be_empty
    expect(specification.files.grep(/\.(noun|verb|adj|adv|sense|exc)\z/)).to be_empty
  end

  # The command version 0.4.6 shipped built its dataset inside the installed gem, which needed root
  # and put data where a reinstall of the gem would overwrite it. The name is kept, because a script
  # or an install note may still call it, and what it does now is what `words data install` does: it
  # writes into the user's data directory and never into the gem.
  it "ships the dictionary command, which writes into the user's data directory" do
    expect(specification.executables).to eq %w[words build_wordnet]
    expect(specification.files).to include "bin/build_wordnet"
  end

  # A push is refused unless the gem asks for mfa, and the two links are what a reader of its page
  # follows to the source it came from and to the notes on what changed.
  it "asks for mfa on a push, and names its source and its changelog" do
    expect(specification.metadata["rubygems_mfa_required"]).to eq "true"
    expect(specification.metadata["source_code_uri"]).to eq "https://github.com/roja/words"
    expect(specification.metadata["changelog_uri"]).to eq "https://github.com/roja/words/blob/master/CHANGELOG.md"
  end

  it "ships the library and its examples, and not the suite" do
    expect(specification.files).to include "examples.rb"
    expect(specification.files).to include "lib/words.rb"
    expect(specification.files.grep(%r{\Aspec/})).to be_empty
  end

  # The README is read in three places: on the repository, on the gem's own page, and inside the
  # unpacked gem. A relative link is dead in the last two unless the file it names travels with the
  # gem, and it is the document that carries the licences of the data that sends a reader looking
  # there. A link to another site is somebody else's page and is left alone, as is an anchor.
  it "ships every page its README links to by a relative path" do
    readme = File.read(File.join(root, "README.md"))
    linked = readme.scan(/\]\(([^)\s]+)\)/).flatten
                   .reject { |target| target.match?(/\A(?:[a-z]+:|#)/) }
                   .map { |target| target.sub(/#.*\z/, "") }
                   .reject(&:empty?)

    expect(linked).not_to be_empty
    expect(specification.files).to include(*linked)
  end
end
