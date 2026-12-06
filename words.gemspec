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

  spec.metadata = {
    "bug_tracker_uri" => "#{spec.homepage}/issues"
  }

  # `words data install` fetches a dictionary, so that the gem answers without a WordNet install
  # of the user's own.
  spec.bindir = "bin"
  spec.executables = ["words"]

  # The gem ships what git tracks, minus the test suite, the CI configuration, and the data gem,
  # which is built and published on its own.
  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z`.split("\x0").reject do |path|
      path.start_with?("spec/", ".github/", "words-data-oewn/", ".") ||
        %w[Gemfile Gemfile.lock].include?(path)
    end
  end

  spec.extra_rdoc_files = %w[CHANGELOG.md LICENSE README.md]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.13"
end
