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
    # A process of its own, with nothing of the suite's load path or the bundler's: what a build of
    # a candidate sees is a plain Ruby reading the library beside it.
    output, errors, status = Open3.capture3({ "WORDS_VERSION" => "1.0.0.rc1", "RUBYOPT" => nil },
                                            RbConfig.ruby, "-I", path, "-e",
                                            'require "words"; puts Words::VERSION')

    expect([status.success?, output.strip]).to eq([true, "1.0.0.rc1"]), errors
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

  it "ships no command that builds a dictionary into the gem" do
    expect(specification.executables).to eq ["words"]
    expect(specification.files.grep(/build_wordnet/)).to be_empty
  end

  it "ships the library and its examples, and not the suite" do
    expect(specification.files).to include "examples.rb"
    expect(specification.files).to include "lib/words.rb"
    expect(specification.files.grep(%r{\Aspec/})).to be_empty
  end
end
