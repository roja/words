# frozen_string_literal: true

module Words

  # The version of the gem. `words.gemspec` reads it from here, and so does `words version`.
  #
  # A release candidate is built with WORDS_VERSION set to the version it carries, such as
  # "1.0.0.rc1", so that building one never takes the number the release itself will have.
  VERSION = ENV.fetch("WORDS_VERSION", "1.0.0").freeze

end
