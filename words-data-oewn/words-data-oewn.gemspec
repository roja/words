# frozen_string_literal: true

require_relative "lib/words/data/oewn/version"

# The data gem for Open English WordNet: the edition's own files, unpacked, so that a machine needs
# no zip reader and no download to read it.
#
# The data is not in the repository: `words-data-oewn/build` fetches the release, checks its digest,
# unpacks it here and generates the tag-sense counts that Open English WordNet does not ship. This
# file therefore lists whatever data the directory holds, and says nothing about whether there is
# any: a gemspec is loaded by Bundler as well as by `gem build`, and refusing here would stop every
# command in the repository for a gem that has not been built yet. `build` refuses instead, and CI
# checks that the gem it builds holds the edition.
Gem::Specification.new do |spec|
  spec.name = "words-data-oewn"
  spec.version = Words::Data::Oewn::VERSION
  spec.authors = ["Roja Buck"]
  spec.email = ["roja@arbia.co.uk"]

  spec.summary = "Open English WordNet 2025 for the words gem, unpacked."
  spec.description = "The WordNet 2025 edition's data files, ready to read, with the sense tag " \
                     "counts Princeton WordNet 3.0 holds for its senses carried across by sense key. " \
                     "Installing it beside the words gem means no download and no zip reader."
  spec.homepage = "https://github.com/roja/words"
  # Two licences, because the gem carries two bodies of work: the edition under CC BY 4.0, and the
  # tag-sense counts, carried across from Princeton WordNet 3.0 by sense key, under the WordNet
  # licence its own terms name and SPDX has no identifier for. Both notices travel with the data.
  spec.licenses = ["CC-BY-4.0", "WordNet"]
  spec.required_ruby_version = ">= 3.1"

  # A push of this gem has to be signed with a second factor, and these are the pages a reader of
  # its own page is sent to.
  spec.metadata = {
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/master/CHANGELOG.md",
    "rubygems_mfa_required" => "true"
  }

  # The data is read by the library, and the version of this gem is the edition's, so the library it
  # names is the one whose API reads that edition.
  spec.add_dependency "words", "~> 1.0"

  # The listing is taken inside the gem's own directory, and so is the check that each path is a
  # file: a build run from anywhere else would otherwise select the names against the caller's
  # directory and ship the readme alone.
  spec.files = Dir.chdir(__dir__) do
    Dir["data/**/*", "lib/**/*.rb", "NOTICE.txt", "README.md"].select { |path| File.file?(path) }
  end
  spec.require_paths = ["lib"]
end
