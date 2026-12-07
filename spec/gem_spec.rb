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

  # A release candidate is built to be installed and looked at, not to be released: it carries a
  # version that says so, so that building one never takes the number the release itself will have.
  it "builds a release candidate under the version the candidate carries" do
    path = File.expand_path("../lib", __dir__)
    # A process of its own, outside the bundler: a bundler reads the gemspec again when it starts,
    # and a version the candidate carries is not the one the lockfile names.
    output, errors, status = Bundler.with_unbundled_env do
      Open3.capture3({ "WORDS_VERSION" => "1.0.0.rc1" }, RbConfig.ruby, "-I", path, "-e",
                     'require "words"; puts Words::VERSION')
    end

    expect([status.success?, output.strip]).to eq([true, "1.0.0.rc1"]), errors
  end

  it "names the Ruby version it needs, and the version is the one tested" do
    expect(specification.required_ruby_version.to_s).to eq ">= 3.1"
  end

  # The version an installed gem answers is its own: a caller that happens to have WORDS_VERSION in
  # its environment, for instance a shell that built a candidate, is not told the gem is another
  # version. What marks the source tree is the gemspec beside the library, which the gem does not
  # ship, so the copy here has the library and no gemspec.
  it "answers its own version where it is not a source tree" do
    Dir.mktmpdir("words-installed") do |installed|
      FileUtils.cp_r(File.join(root, "lib"), installed)
      output, errors, status = Bundler.with_unbundled_env do
        Open3.capture3({ "WORDS_VERSION" => "9.9.9" }, RbConfig.ruby, "-I", File.join(installed, "lib"), "-e",
                       'require "words"; puts Words::VERSION')
      end

      expect([status.success?, output.strip]).to eq([true, "1.0.0"]), errors
    end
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

  it "ships no command that builds a dictionary into the gem" do
    expect(specification.executables).to eq ["words"]
    expect(specification.files.grep(/build_wordnet/)).to be_empty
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
end
