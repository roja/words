# frozen_string_literal: true

require_relative "lib/words-wordnet/version"

# The name `words` was published under in 2012, kept so that an install note or a Gemfile from that
# year still resolves. It carries no code: it installs `words` and requires it, so a program that
# asks for the old name gets the library rather than a gem nobody maintains.
Gem::Specification.new do |spec|
  spec.name = "words-wordnet"
  spec.version = WordsWordnet::VERSION
  spec.authors = ["Roja Buck"]
  spec.email = ["roja@arbia.co.uk"]

  spec.summary = "The old name for words: it installs words."
  spec.description = "This gem was the second name `words` was published under. It now installs " \
                     "`words`; depend on `words` directly."
  spec.homepage = "https://github.com/roja/words"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  # A push of this gem has to be signed with a second factor, as the library's does, and these are
  # the pages a reader of its own page is sent to.
  spec.metadata = {
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "source_code_uri" => spec.homepage,
    "changelog_uri" => "#{spec.homepage}/blob/master/CHANGELOG.md",
    "rubygems_mfa_required" => "true"
  }

  # One dependency, and it is the whole of what this gem does: installing it installs the library,
  # at a version whose API answers the name a 2012 program was written against.
  spec.add_dependency "words", "~> 1.0"

  # The name they typed is answered by the library, so the message is the only place a reader
  # learns that the name has moved rather than that the gem is merely deprecated.
  spec.post_install_message = "This gem was the second name `words` was published under. It now " \
                              "installs `words`; depend on `words` directly."

  # There is no code here of its own, so the listing is the one require file and the version it
  # names. Both are read from this directory, so a build run from the repository's root selects the
  # same two files.
  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*.rb", "README.md"].select { |path| File.file?(path) }
  end
  spec.require_paths = ["lib"]

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.13"
end
