# frozen_string_literal: true

require "fileutils"
require "rubygems/package"
require "zlib"

module Words
  module Data

    # The archive a release is distributed as: it holds the dictionary's data files under a
    # directory of their own, the licence beside them, and the rest of a WordNet distribution,
    # which a dictionary does not need.
    class Archive

      # @param [Release] release The dictionary this archive holds.
      def initialize(release)
        @release = release
      end

      # Whether a release is installed where it belongs, as the notice beside it records it.
      #
      # @param [String] destination The directory a release is installed in.
      # @param [Release] release The dictionary wanted.
      # @return [true, false] Whether the copy there is the one this version would fetch.
      def self.installed?(destination, release)
        notice = File.join(destination, NOTICE_FILE)
        File.exist?(File.join(destination, "data.noun")) && File.exist?(notice) &&
          File.read(notice).include?(release.sha256)
      end

      # Unpacks the dictionary's data files, its licence and the notice it travels with into the
      # directory given, replacing what was there.
      #
      # @param [String] path The archive, already verified.
      # @param [String] destination The directory to write.
      # @return [String] The directory written.
      # @raise [BadWordnetDataset] If the archive holds none of the release's data files.
      def unpack(path, destination)
        staging = "#{destination}.#{Process.pid}"
        FileUtils.rm_rf(staging)
        FileUtils.mkdir_p(staging)
        write_data(path, staging)
        write_notice(staging)
        replace(staging, destination)
        destination
      ensure
        FileUtils.rm_rf(staging) if staging && File.exist?(staging)
      end

    private

      # Writes the dictionary's own files, and its licence, out of the archive.
      def write_data(path, staging)
        prefix = "#{@release.archive_directory}/"
        written = 0

        each_member(path) do |name, body|
          target = target_of(name, prefix, staging)
          next if target.nil?

          File.binwrite(target, body)
          written += 1
        end

        raise BadWordnetDataset, no_files_message(path) if written.zero?
      end

      def each_member(path)
        Zlib::GzipReader.open(path) do |gzip|
          Gem::Package::TarReader.new(gzip) do |tar|
            tar.each { |entry| yield entry.full_name, entry.read if entry.file? }
          end
        end
      end

      # Where one member of the archive is written, or nil for the members that are not kept.
      def target_of(name, prefix, staging)
        base = File.expand_path(staging)
        target = if name.start_with?(prefix)
                   File.join(base, name.delete_prefix(prefix))
                 elsif name == @release.licence
                   File.join(base, LICENCE_FILE)
                 end
        return nil if target.nil?
        return nil unless File.expand_path(target).start_with?("#{base}#{File::SEPARATOR}")

        target
      end

      # Writes the notice the dictionary travels with: what it is, where it came from, and the
      # terms it is distributed under.
      def write_notice(staging)
        notice = "#{@release.name}, fetched from #{@release.url}\n\n" \
                 "Archive SHA-256: #{@release.sha256}\n\n#{@release.attribution}\n"
        File.write(File.join(staging, NOTICE_FILE), notice)
      end

      # Puts the unpacked copy where the dictionary belongs, in place of the one there.
      def replace(staging, destination)
        FileUtils.mkdir_p(File.dirname(destination))
        FileUtils.rm_rf(destination)
        File.rename(staging, destination)
      end

      def no_files_message(path)
        "#{path} holds no files under #{@release.archive_directory}"
      end

    end

  end
end
