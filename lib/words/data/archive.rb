# frozen_string_literal: true

require "fileutils"
require "rubygems/package"
require "securerandom"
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

      # The files a release needs before it can be read: a dictionary's data and index files, or the
      # release's own list, which is what a dataset that is not a dictionary names.
      #
      # @param [Release] release The release.
      # @return [Array<String>] The file names, relative to the copy.
      def self.required_files(release)
        release.required_files || REQUIRED_FILES
      end

      # @param [Release] release The release this archive holds.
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
        required = required_files(release).map { |name| File.join(destination, name) }
        required.all? { |path| File.exist?(path) } && File.exist?(notice) &&
          File.read(notice).include?(release.sha256)
      end

      # Unpacks the dictionary's data files, its licence and the notice it travels with into a copy
      # of its own, and names that copy in the place of the one before it. Nothing a reader resolves
      # is moved or removed while the copy is written, so a re-install costs a lookup nothing.
      #
      # @param [String] path The archive, already verified.
      # @param [String] destination The directory the release is kept in.
      # @return [String] The copy written.
      # @raise [BadWordnetDataset] If the archive holds none of the release's data files.
      def unpack(path, destination)
        discard_unreachable(destination)
        copy = empty_directory(File.join(destination, "#{@release.sha256[0, 8]}-#{SecureRandom.hex(4)}"))
        write_data(path, copy)
        write_notice(copy)
        Pointer.point_at(destination, copy)
        copy
      ensure
        FileUtils.rm_rf(copy) if copy && !named?(destination, copy)
      end

      # An empty directory to unpack into, in place of one a run that was killed left behind.
      def empty_directory(path)
        FileUtils.rm_rf(path)
        FileUtils.mkdir_p(path)
        path
      end

      private

      # Removes what no reader can reach: the copies a re-install left behind, and the staging and
      # backup directories of an install that was killed. The copy the pointer names stays, and
      # everything stays while there is no pointer, which is a dictionary an earlier version
      # unpacked and this one has not replaced yet.
      def discard_unreachable(destination)
        FileUtils.rm_rf(["#{destination}.new", "#{destination}.old"])
        return unless File.directory?(destination)

        kept = Pointer.name(destination)
        return if kept.nil?

        (Dir.children(destination) - [Pointer::FILE, kept]).each do |name|
          FileUtils.rm_rf(File.join(destination, name))
        end
      end

      # Whether a reader resolving the dictionary is given the copy just written.
      def named?(destination, copy)
        Pointer.live(destination) == copy
      end

      # Writes the dictionary's own files, and its licence, out of the archive. A dictionary is
      # only one that carries both: data files to read, and the licence they are read under.
      def write_data(path, staging)
        prefix = "#{@release.archive_directory}/"
        written = []

        each_member(path) { |name, body| write_member(name, body, prefix, staging, written) }

        check_written(path, written)
      end

      # Whether what was written is enough for the release to be read. A dictionary is read through
      # its index files, which carry the offsets of every entry, so a copy without data.noun is not
      # one a reader can open; an archive of one sample file is how a fetch is exercised, and the
      # index it lacks is what an install of a whole dictionary has. A dataset names the files it is
      # read from, and every one of them is needed.
      def check_written(path, written)
        if @release.dictionary?
          raise BadWordnetDataset, no_files_message(path) unless written.include?("data.noun")

          raise BadWordnetDataset, no_licence_message(path) unless written.include?(LICENCE_FILE)
          return
        end

        missing = self.class.required_files(@release) - written
        raise BadWordnetDataset, missing_files_message(path, missing) unless missing.empty?
      end

      # Writes one member of the archive where it belongs, noting the name it was written at, or
      # passes over the members a dictionary does not need. The name is the one inside the copy,
      # because that is where a reader opens a dictionary's files: a data file written in a
      # directory below the copy is one no reader would open.
      def write_member(name, body, prefix, staging, written)
        target = target_of(name, prefix, staging)
        return if target.nil?

        written_name = target.delete_prefix("#{File.expand_path(staging)}#{File::SEPARATOR}")
        # A dictionary's archive carries a whole distribution, which a reader wants all of; a
        # dataset's carries papers and further sets beside the files this version reads, and those
        # are not written, so an install is the size of what it is read for.
        return if !@release.dictionary? && !self.class.required_files(@release).include?(written_name)

        FileUtils.mkdir_p(File.dirname(target))
        File.binwrite(target, body)
        written << written_name
      end

      # Every member of the archive, whichever way it is packed: a dictionary comes as tar.gz and the
      # evocation release as zip, and an install reads both through this one path.
      def each_member(path, &block)
        return Zip.new(path).each_member(&block) if Zip.packed_as_zip?(path)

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

      def no_files_message(path)
        "#{path} holds no data files under #{@release.archive_directory}: a dictionary is the files " \
          "of its parts of speech, and this archive does not carry data.noun among them."
      end

      # What is said of a dataset that is short of a file it is read from: which one, and that the
      # release names them.
      def missing_files_message(path, missing)
        "#{path} carries none of #{missing.join(', ')} under #{@release.archive_directory}, so " \
          "#{@release.name} cannot be read from it. Nothing was installed."
      end

      def no_licence_message(path)
        "#{path} carries the dictionary's data files and not the licence they are read under " \
          "(#{@release.licence}). A dictionary is only installed with the terms it travels with."
      end

    end

  end
end
