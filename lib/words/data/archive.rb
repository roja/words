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

      # The files a dictionary needs before it can be read: the data and index files of each part
      # of speech.
      REQUIRED_FILES = %w[
        data.noun data.verb data.adj data.adv
        index.noun index.verb index.adj index.adv
      ].freeze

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
        required = REQUIRED_FILES.map { |name| File.join(destination, name) }
        required.all? { |path| File.exist?(path) } && File.exist?(notice) &&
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
        staging = empty_directory("#{destination}.new")
        write_data(path, staging)
        write_notice(staging)
        replace(staging, destination)
        destination
      ensure
        FileUtils.rm_rf(staging) if staging && File.exist?(staging)
      end

      # An empty directory to unpack into, in place of one a run that was killed left behind.
      def empty_directory(path)
        FileUtils.rm_rf(path)
        FileUtils.mkdir_p(path)
        path
      end

      private

      # Writes the dictionary's own files, and its licence, out of the archive. A dictionary is
      # only one that carries both: data files to read, and the licence they are read under.
      def write_data(path, staging)
        prefix = "#{@release.archive_directory}/"
        written = []

        each_member(path) { |name, body| write_member(name, body, prefix, staging, written) }

        raise BadWordnetDataset, no_files_message(path) unless written.include?("data.noun")
        raise BadWordnetDataset, no_licence_message(path) unless written.include?(LICENCE_FILE)
      end

      # Writes one member of the archive where it belongs, noting what it was, or passes over the
      # members a dictionary does not need.
      def write_member(name, body, prefix, staging, written)
        target = target_of(name, prefix, staging)
        return if target.nil?

        FileUtils.mkdir_p(File.dirname(target))
        File.binwrite(target, body)
        written << File.basename(target)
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

      # Puts the unpacked copy where the dictionary belongs, in place of the one there. The copy
      # there is renamed aside rather than deleted first, so a reader opening the dictionary
      # during the swap finds one or the other, and the window in which it finds neither is the
      # time two renames take rather than the time an unpacking takes.
      def replace(staging, destination)
        previous = "#{destination}.old"
        FileUtils.mkdir_p(File.dirname(destination))
        FileUtils.rm_rf(previous)
        File.rename(destination, previous) if File.exist?(destination)
        File.rename(staging, destination)
        FileUtils.rm_rf(previous)
      end

      def no_files_message(path)
        "#{path} holds no data files under #{@release.archive_directory}: a dictionary is the files " \
          "of its parts of speech, and this archive does not carry data.noun among them."
      end

      def no_licence_message(path)
        "#{path} carries the dictionary's data files and not the licence they are read under " \
          "(#{@release.licence}). A dictionary is only installed with the terms it travels with."
      end

    end

  end
end
