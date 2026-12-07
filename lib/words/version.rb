# frozen_string_literal: true

module Words

  # The version of the gem. `words.gemspec` reads it from here, and so does `words version`.
  #
  # It is a constant, and the environment is not consulted: a variable set wherever a gem is built or
  # run would rename it, so the number a release ships under would be whatever a shell happened to
  # hold. What a build carries is written here, in the source, and nowhere else.
  VERSION = "1.0.0"

end
