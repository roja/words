# frozen_string_literal: true

module Words
  module Data

    # The gem that carries an edition of a dictionary already unpacked, so that a machine can read
    # one without a download and without a zip reader.
    module DataGem

      # The gem's name, as it is published.
      NAME = "words-data-oewn"

      class << self

        # The directory the gem keeps its edition in.
        #
        # The gem is found by name rather than required: installing it is all a user has to do.
        #
        # @return [String, nil] The directory, or nil when the gem is not installed.
        def directory
          path = File.join(::Gem::Specification.find_by_name(NAME).full_gem_path, "data")
          File.directory?(path) ? path : nil
        rescue ::Gem::LoadError
          nil
        end

      end

    end
  end
end
