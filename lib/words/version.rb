# frozen_string_literal: true

module Words

  # The version of the gem. `words.gemspec` reads it from here, and so does `words version`.
  #
  # A release candidate is built from the source tree with WORDS_VERSION set to the version it
  # carries, such as "1.0.0.rc1", so that building one never takes the number the release itself
  # will have. Only a source tree answers it: the gemspec travels with the source and not with the
  # gem, so an installed gem answers the number it was built with, and a WORDS_VERSION left in the
  # environment of a program that calls the gem cannot rename it.
  VERSION = begin
    named = ENV["WORDS_VERSION"].to_s
    built = !named.empty? && File.exist?(File.expand_path("../../words.gemspec", __dir__))

    built ? named.dup : "1.0.0"
  end.freeze

end
