# frozen_string_literal: true

# The data gem is published on its own and installed beside the library, so what it says about
# itself is what a user reads before they install it: the version is the edition's, and the library
# it is read by is the one it names.
RSpec.describe "what the data gem says about itself" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:specification) do
    Gem::Specification.load(File.join(root, "words-data-oewn", "words-data-oewn.gemspec"))
  end
  let(:words) { specification.runtime_dependencies.find { |each| each.name == "words" } }

  # The gem's version follows the edition it carries, so it is not the library's number: a reader
  # who sees 2025.1.0 asks the README why, and the README answers.
  it "carries the edition's year in its version, and reads the library of this major version" do
    expect(specification.version.to_s).to start_with "2025."
    expect(words).not_to be_nil
    expect(words.requirement.to_s).to eq "~> 1.0"
  end

  it "asks for mfa on a push, and names its source and its changelog" do
    expect(specification.metadata["rubygems_mfa_required"]).to eq "true"
    expect(specification.metadata["source_code_uri"]).to eq "https://github.com/roja/words"
    expect(specification.metadata["changelog_uri"]).to eq "https://github.com/roja/words/blob/master/CHANGELOG.md"
  end

  # CC BY 4.0 is the edition's licence, and the notice and Princeton's licence travel beside the
  # data: a gem that shipped the edition without them would be a licence fault. The listing is taken
  # in the gem's own directory, so it is checked from a copy elsewhere: resolved against the caller,
  # it would name the readme alone.
  it "is licensed as the edition is, and ships the data with both notices" do
    expect(specification.license).to eq "CC-BY-4.0"

    Dir.mktmpdir("words-data-oewn-spec") do |dir|
      built = File.join(dir, "words-data-oewn")
      FileUtils.mkdir_p(File.join(built, "data"))
      %w[lib words-data-oewn.gemspec README.md].each do |name|
        FileUtils.cp_r(File.join(root, "words-data-oewn", name), built)
      end
      %w[NOTICE.txt LICENSE-princeton data.noun].each { |name| FileUtils.touch(File.join(built, "data", name)) }

      listed = nil
      capture_warnings { listed = Gem::Specification.load(File.join(built, "words-data-oewn.gemspec")) }

      expect(listed.files)
        .to include "data/NOTICE.txt", "data/LICENSE-princeton", "data/data.noun",
                    "lib/words/data/oewn/counts.rb"
    end
  end
end
