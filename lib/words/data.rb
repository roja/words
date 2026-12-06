# frozen_string_literal: true

require "digest"
require "net/http"
require "tmpdir"
require "uri"

require_relative "data/releases"
require_relative "data/archive"
require_relative "data/data_gem"

module Words

  # Fetches a WordNet dictionary into the user's own data directory, so that the gem answers out
  # of the box on a machine with nothing installed.
  #
  # No WordNet data is shipped in the gem. A dictionary is downloaded when it is asked for, and
  # the licence it travels under is unpacked beside it, taken from the archive itself rather than
  # written out again here.
  module Data

    # The largest archive this version will read, so a reply from the network that is not a
    # dictionary is refused before it is written.
    MAXIMUM_BYTES = 64 * 1024 * 1024
    # How many redirects a download follows before it gives up.
    REDIRECTS = 5
    # The file a dictionary's licence is unpacked to.
    LICENCE_FILE = "LICENSE"
    # The file naming the dictionary and the terms it is distributed under.
    NOTICE_FILE = "NOTICE.txt"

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

        base = ENV["XDG_DATA_HOME"]
        base = File.join(Dir.home, ".local", "share") if base.nil? || base.empty?
        File.join(base, "words")
      rescue ArgumentError
        nil # no home directory to keep data under, so there is nowhere to install one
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

      # Fetches a dictionary and unpacks it, replacing the copy already installed.
      #
      # @param [String] name The name of a release, as RELEASES holds it.
      # @param [String, nil] archive An archive already downloaded, which is verified and unpacked
      #   rather than fetched again.
      # @return [String] The directory the dictionary was installed in.
      # @raise [BadWordnetDataset] If the name is unknown or the archive is not the one expected.
      def install(name, archive = nil)
        release = self.release(name)
        destination = directory(release)
        return destination if archive.nil? && Archive.installed?(destination, release)

        archive ||= download(release)
        verify(archive, release.sha256)
        unpack(release, archive, destination)
        destination
      end

      # The release of that name.
      #
      # @param [String] name The name of a release, as RELEASES holds it.
      # @return [Release] The dictionary.
      # @raise [BadWordnetDataset] If this version fetches no dictionary of that name.
      def release(name)
        RELEASES.fetch(name) { raise BadWordnetDataset, unknown_name_message(name) }
      end

      # Fetches a release's archive into a temporary file, following redirects.
      #
      # @param [Release] release The dictionary to fetch.
      # @return [String] The path of the file fetched.
      # @raise [BadWordnetDataset] If the reply is not the archive, or redirects too often.
      def download(release)
        uri = URI.parse(release.url)
        path = File.join(Dir.tmpdir, "words-#{release.directory}-#{Process.pid}.tar.gz")

        REDIRECTS.times do
          redirect = fetch(uri, path)
          return path if redirect.nil?

          uri = redirect
        end

        raise BadWordnetDataset, "the download of #{release.name} redirected more than #{REDIRECTS} " \
                                 "times: #{release.url}"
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

      # Fetches one address into a file: nil when the body was written there, or the address a
      # redirect points at.
      def fetch(uri, path)
        redirect = nil
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
          http.request(Net::HTTP::Get.new(uri.request_uri)) do |response|
            redirect = answer(response, uri, path)
          end
        end
        redirect
      end

      def answer(response, uri, path)
        case response
        when Net::HTTPSuccess then write_body(response, path, uri)
        when Net::HTTPRedirection then URI.join(uri.to_s, response["location"])
        else
          raise BadWordnetDataset, "#{uri} answered #{response.code} #{response.message}, so there " \
                                   "is no archive to unpack."
        end
      end

      def write_body(response, path, uri)
        size = 0
        File.open(path, "wb") do |file|
          response.read_body do |chunk|
            size += chunk.bytesize
            raise BadWordnetDataset, "#{uri} answered more than #{MAXIMUM_BYTES} bytes" if size > MAXIMUM_BYTES

            file.write(chunk)
          end
        end
        nil
      end

    end

  end

end
