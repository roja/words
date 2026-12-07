# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"
require "tmpdir"
require "uri"

require_relative "data/releases"
require_relative "data/archive"
require_relative "data/data_gem"
require_relative "data/fetch"

module Words

  # Fetches a WordNet dictionary into the user's own data directory, so that the gem answers out
  # of the box on a machine with nothing installed.
  #
  # No WordNet data is shipped in the gem. A dictionary is downloaded when it is asked for, and
  # the licence it travels under is unpacked beside it, taken from the archive itself rather than
  # written out again here.
  #
  # The name is the one this module has always had. Inside the Words namespace it shadows Ruby's
  # own `::Data`, which 0.4.6 was written before: a file here that needs both names the other one
  # with its two leading colons, as `::Data.define` does.
  module Data

    # The file a dictionary's licence is unpacked to.
    LICENCE_FILE = "LICENSE"
    # The file naming the dictionary and the terms it is distributed under.
    NOTICE_FILE = "NOTICE.txt"
    # What an install fails with when the file system will not take it.
    FILE_FAILURES = [
      SystemCallError, IOError
    ].freeze

    class << self

      # The directory dictionaries are kept under, or nil when there is nowhere to keep one.
      #
      # WORDS_DATA_DIR names it, and an empty WORDS_DATA_DIR says the gem keeps no dictionary of
      # its own. Otherwise it is the user's data directory, under XDG_DATA_HOME when that is set.
      #
      # @return [String, nil] The directory, or nil for none.
      def home
        return nil if ENV["WORDS_DATA_DIR"] == ""
        return ENV["WORDS_DATA_DIR"] if ENV["WORDS_DATA_DIR"]

        File.join(base_directory, "words")
      rescue ArgumentError
        nil # no home directory to keep data under, so there is nowhere to install one
      end

      # The directory this system keeps a program's own data in for the user: %LOCALAPPDATA% on
      # Windows, where a program's data belongs outside the profile, and XDG_DATA_HOME or
      # ~/.local/share everywhere else.
      #
      # @return [String] The directory.
      def base_directory
        return ENV["LOCALAPPDATA"] if windows? && ENV["LOCALAPPDATA"]

        base = ENV["XDG_DATA_HOME"]
        base = File.join(Dir.home, ".local", "share") if base.nil? || base.empty?
        base
      end

      # Whether this system keeps a program's own data outside the user's profile: a Windows path
      # has a separator of its own, which no other system has.
      #
      # @return [true, false] Whether this is Windows.
      def windows?
        File::ALT_SEPARATOR == "\\"
      end

      # The directory a release is installed in.
      #
      # @param [Release] release The dictionary wanted.
      # @return [String] The directory.
      # @raise [BadWordnetDataset] If there is no data directory to install into.
      def directory(release)
        root = home
        if root.nil?
          raise BadWordnetDataset, "there is no directory to install a dictionary in: WORDS_DATA_DIR " \
                                   "is empty and there is no home directory. Name one with WORDS_DATA_DIR."
        end

        File.join(root, "wordnet", release.directory)
      end

      # Every directory a dictionary may have been placed in, for the search a dictionary path of
      # :search makes: an installed data gem first, then the ones this version installs, then any
      # other the user put there by hand.
      #
      # @return [Array<String>] The directories, in the order they are tried.
      def directories
        packed = DataGem.directory
        root = home
        return [packed].compact if root.nil?

        root = File.join(root, "wordnet")
        known = RELEASES.map { |_, release| File.join(root, release.directory) }
        ([packed, root] + known + Dir.glob(File.join(root, "*")).sort).compact.uniq
      end

      # Whether a dictionary is already installed, so that a program can ask before it fetches one.
      #
      # @param [String, Release] name The name of a release, as RELEASES holds it, or the release.
      # @return [true, false] Whether its directory holds every file a dictionary is read from, the
      #   notice it travels with, and the digest of the archive it came from.
      # @raise [BadWordnetDataset] If the name is unknown.
      def installed?(name)
        release = name.is_a?(Release) ? name : self.release(name)
        Archive.installed?(directory(release), release)
      end

      # Fetches a dictionary and unpacks it, replacing the copy already installed.
      #
      # One install of a dictionary runs at a time. A second waits for the first and then answers
      # with the copy that is there, so two programs asking at once both succeed rather than one
      # tripping over the other's unpacking.
      #
      # @param [String] name The name of a release, as RELEASES holds it.
      # @param [String, nil] archive An archive already downloaded, which is verified and unpacked
      #   rather than fetched again.
      # @return [String] The directory the dictionary was installed in.
      # @raise [BadWordnetDataset] If the name is unknown, the archive is not the one expected, or
      #   the machine cannot fetch or write it.
      def install(name, archive = nil)
        release = self.release(name)
        destination = directory(release)

        with_install_lock(destination) do
          next destination if archive.nil? && Archive.installed?(destination, release)

          with_archive(release, archive) { |path| unpack(release, path, destination) }
          destination
        end
      rescue *FILE_FAILURES => e
        raise BadWordnetDataset, file_message(destination, e)
      end

      # The release of that name.
      #
      # @param [String] name The name of a release, as RELEASES holds it.
      # @return [Release] The dictionary.
      # @raise [BadWordnetDataset] If this version fetches no dictionary of that name.
      def release(name)
        RELEASES.fetch(name) { raise BadWordnetDataset, unknown_name_message(name) }
      end

      # Checks an archive against the digest recorded for it.
      #
      # @param [String] archive The file to check.
      # @param [String] expected The digest it should have, as hexadecimal.
      # @return [true] When the digest matches.
      # @raise [BadWordnetDataset] When it does not.
      def verify(archive, expected)
        found = Digest::SHA256.file(archive).hexdigest
        return true if found == expected

        raise BadWordnetDataset, "#{archive} has the SHA-256 #{found}, and the archive this version " \
                                 "expects has #{expected}. Nothing was unpacked from it: a dictionary " \
                                 "that is not the one expected is refused rather than guessed at."
      end

      # Unpacks a release's data files, licence and notice into its directory, replacing what was
      # there.
      #
      # @param [Release] release The dictionary to unpack.
      # @param [String] archive The archive, already verified.
      # @param [String] destination The directory to write.
      # @return [String] The directory written.
      def unpack(release, archive, destination)
        Archive.new(release).unpack(archive, destination)
      end

      private

      def unknown_name_message(name)
        "there is no dictionary called #{name}. This version fetches: #{RELEASES.keys.join(', ')}."
      end

      # Runs the block holding this dictionary's install lock, so that an install of it waits for
      # one already running rather than unpacking into the same directory at the same time. The
      # lock is a file beside the dictionary, and it is left in place: it holds nothing.
      def with_install_lock(destination)
        FileUtils.mkdir_p(File.dirname(destination))
        File.open("#{destination}.lock", File::RDWR | File::CREAT, 0o644) do |lock|
          lock.flock(File::LOCK_EX)
          yield
        end
      end

      # Yields the path of a released archive: the one named, or one fetched into a temporary
      # directory of its own, which is removed afterwards whatever happens. A download therefore
      # leaves no archive behind, whether it finished or not, and its name is one no other program
      # can know in advance to plant a link at.
      def with_archive(release, archive)
        unless archive.nil?
          verify(archive, release.sha256)
          return yield(archive)
        end

        Dir.mktmpdir("words-#{release.directory}-") do |directory|
          path = File.join(directory, "archive.tar.gz")
          Fetch.to(release, path)
          verify(path, release.sha256)
          yield path
        end
      end

      # What to do when the machine will not take the files, rather than only that it did not.
      def file_message(destination, error)
        "could not install a dictionary in #{destination}: #{error.message}. Name a directory this " \
          "account can write with WORDS_DATA_DIR, and one with room for the archive and the " \
          "dictionary beside it."
      end

    end

  end

end
