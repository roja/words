# frozen_string_literal: true

module Words
  module Data

    # The gem that carries an edition of a dictionary already unpacked, so that a machine can read
    # one without a download and without a zip reader.
    module DataGem

      # The gem's name, as it is published.
      NAME = "words-data-oewn"

      class << self

        # The directory the newest installed version of the gem keeps its edition in, or nil when
        # the gem is not installed.
        #
        # The gem is found through the gemspecs installed on this machine rather than through the set
        # of gems a program loaded: under Bundler that set is the bundle's, so a gem installed beside
        # it would be missed and the same machine would answer differently inside and outside a
        # bundle. The newest installed version is the one read.
        #
        # @return [String, nil] The directory, or nil when the gem is not installed.
        def directory
          directories.first
        end

        # Every installed version's data directory, newest first, so that a search can read the one
        # whose edition it was pinned to even when a newer version is installed beside it. A version
        # whose data directory is not there is passed over, since a path that holds no dictionary is
        # one a search would try and fail to read.
        #
        # @return [Array<String>] The directories.
        def directories
          specifications.filter_map do |specification|
            path = File.join(specification.full_gem_path, "data")
            path if File.directory?(path)
          end
        end

        # The installed specifications of the gem, wherever this machine keeps gems, newest first.
        #
        # @return [Array<Gem::Specification>] The specifications.
        def specifications
          gem_paths
            .flat_map { |base| Dir[File.join(base, "specifications", "#{NAME}-*.gemspec")] }
            .filter_map { |file| load_specification(file) }
            .sort_by(&:version)
            .reverse
        end

        # The directories this machine keeps gems in.
        #
        # Ruby's own set is the one a program reads, and Bundler replaces it with the bundle's when
        # the bundle has a path: `bundle config path vendor/bundle` makes `Gem.path` the vendor
        # directory alone, so a gem installed on the machine beside the bundle is invisible and the
        # same machine would answer with another edition inside a bundle and outside it. The set
        # Bundler replaced is read back from its own record of the environment, and the installation
        # the Ruby itself belongs to is always read, since a bundle never holds one.
        #
        # @return [Array<String>] The directories.
        def gem_paths
          paths = Array(::Gem.path) + Array(::Gem.default_dir) + Array(::Gem.user_dir)
          paths += replaced_paths if defined?(::Bundler)
          paths.compact.reject(&:empty?).uniq
        end

        private

        # The gem directories Bundler took over: what the environment named before the bundle set
        # itself up, as Bundler recorded it. A bundle that replaced nothing answers the same set
        # again, which the caller's `uniq` folds away.
        def replaced_paths
          recorded = ::Bundler.original_env
          [recorded["GEM_HOME"], *Array(recorded["GEM_PATH"]).flat_map do |value|
            value.to_s.split(File::PATH_SEPARATOR)
          end]
        rescue StandardError
          []
        end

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
