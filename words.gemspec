# frozen_string_literal: true

require_relative "lib/words/version"

Gem::Specification.new do |spec|
  spec.name = "words"
  spec.version = Words::VERSION
  spec.authors = ["Roja Buck"]
  spec.email = ["roja@arbia.co.uk"]

  spec.summary = "A fast interface to WordNet, in pure Ruby."
  spec.description = "Look a word up in WordNet and get its senses, definitions and relations " \
                     "(synonyms, hypernyms, antonyms and more). The dictionary is read from the " \
                     "WordNet data files directly, so no compiled extension is needed."
  spec.homepage = "https://github.com/roja/words"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  # A push of this gem has to be signed with a second factor, and these are the pages a reader of
  # the gem's own page is sent to: where the source lives, and what changed.
  spec.metadata = {
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/master/CHANGELOG.md",
    "rubygems_mfa_required" => "true"
  }

  # `words data install` fetches a dictionary, so that the gem answers without a WordNet install
  # of the user's own.
  spec.bindir = "bin"
  spec.executables = %w[words build_wordnet]

  # What the gem ships: the library, the commands, the documents and the logo. It is read from the
  # tree rather than from git, so the gem builds from a copy that has no repository behind it: the
  # test suite, the CI configuration and the data gem, which is published on its own, are left out.
  # The pages under `docs/` travel because the README links them, the licence detail among them.
  spec.files = Dir.chdir(__dir__) do
    Dir["{lib,bin}/**/*.rb", "bin/words", "bin/build_wordnet", "docs/assets/*.svg", "docs/*.md", "*.md",
        "LICENSE", "CHANGELOG.md", "examples.rb"]
  end

  spec.extra_rdoc_files = %w[CHANGELOG.md LICENSE README.md]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.13"
end
