# frozen_string_literal: true

module Words
  module Data

    # The gem that carries an edition of a dictionary already unpacked, so that a machine can read
    # one without a download and without a zip reader.
    module DataGem

      # The gem's name, as it is published.
      NAME = "words-data-oewn"

      class << self

        # The directory the gem keeps its edition in, or nil when the gem is not installed.
        #
        # The gem is found through the gemspecs installed on this machine rather than through the set
        # of gems a program loaded: under Bundler that set is the bundle's, so a gem installed beside
        # it would be missed and the same machine would answer differently inside and outside a
        # bundle. The newest installed version is the one read.
        #
        # @return [String, nil] The directory, or nil when the gem is not installed.
        def directory
          specifications.each do |specification|
            path = File.join(specification.full_gem_path, "data")
            return path if File.directory?(path)
          end

          nil
        end

        # The installed specifications of the gem, wherever this machine keeps gems, newest first.
        #
        # @return [Array<Gem::Specification>] The specifications.
        def specifications
          ::Gem.path
               .flat_map { |base| Dir[File.join(base, "specifications", "#{NAME}-*.gemspec")] }
               .filter_map { |file| load_specification(file) }
               .sort_by(&:version)
               .reverse
        end

        private

        # One gemspec, or nil when it cannot be read: a gem being installed or removed leaves one
        # behind briefly, and a search is no place to fail.
        def load_specification(file)
          specification = ::Gem::Specification.load(file)
          specification if specification && specification.name == NAME
        rescue StandardError
          nil
        end

      end

    end
  end
end
