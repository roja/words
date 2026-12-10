# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"

module Words

  # The cached copy of a dictionary's lookup index, kept outside the gem.
  #
  # A cached copy is named after a digest of the files the index is read from, and is used only
  # when every position it holds still lands on an entry that begins with the same characters.
  # Anything else is ignored: a stale copy costs a rebuild, but it can never be the reason a
  # lookup answers wrongly.
  class IndexCache

    # The shape of a cached copy. Change it with the shape, so older copies are rebuilt.
    FORMAT = 1
    # The files a lookup index is read from. They alone decide the digest, and so the cache key.
    FILES = %w[index.noun index.verb index.adj index.adv].freeze

    class << self

      # The directory cached copies are kept in: the user's cache directory, or the one
      # WORDS_CACHE_DIR names. An empty WORDS_CACHE_DIR keeps no copy at all.
      #
      # @return [String, nil] The directory to cache in, or nil to keep no cache.
      def default_dir
        return nil if ENV["WORDS_CACHE_DIR"] == ""
        return ENV["WORDS_CACHE_DIR"] if ENV["WORDS_CACHE_DIR"]

        base = ENV["XDG_CACHE_HOME"]
        base = File.join(Dir.home, ".cache") if base.nil? || base.empty?
        File.join(base, "words")
      rescue ArgumentError
        nil # no home directory to cache under, so the index is read afresh each time
      end

      # A digest of the files an index is read from, by their names, sizes and modification
      # times: cheap, where reading them again would cost more than the copy it names. A caller
      # that reads a table from a different set of files names that set instead.
      #
      # The digest only names the copy. What makes the copy safe to use is the check in
      # #read: every position in it must still land on an entry that begins with the same
      # characters, so a copy named for files it does not fit is never used, whatever its name.
      #
      # @param [String] directory The directory holding a dictionary's data files.
      # @param [Array<String>] files The names of the files the digest covers.
      # @return [String] The digest, as hexadecimal.
      def fingerprint(directory, files = FILES)
        digest = Digest::SHA256.new
        files.each do |name|
          path = File.join(directory, name)
          next unless File.exist?(path)

          stat = File.stat(path)
          digest << "#{name}:#{stat.size}:#{stat.mtime.to_i}.#{stat.mtime.nsec}\n"
        end
        digest.hexdigest
      end

      # The table cached at the path given, if there is one there and it still fits the files.
      #
      # @param [String, nil] path The file the copy is kept in.
      # @param [String] directory The directory holding a dictionary's data files.
      # @return [Hash, nil] The table, or nil if there is no copy fit to use.
      def read(path, directory)
        return nil unless path && File.exist?(path)

        copy = JSON.parse(File.read(path))
        return nil unless copy.is_a?(Hash) && copy["format"] == FORMAT

        copy["prefixes"] if fits?(directory, copy["prefixes"])
      rescue StandardError
        nil # a copy that cannot be read is rebuilt rather than reported
      end

      # Writes a table to the path given, replacing any copy already there.
      #
      # @param [String, nil] path The file to keep the copy in.
      # @param [Hash] prefixes The table to cache.
      # @return [true, false] Whether a copy was written.
      def write(path, prefixes)
        write_whole(path) { |file| file.write(JSON.generate({ "format" => FORMAT, "prefixes" => prefixes })) }
      end

      # Writes a file of the path given, from one made for it and moved over the copy it replaces.
      #
      # The file it writes to is made exclusively, so a name that is already there, a link planted at
      # it among others, is refused rather than written through: the cache directory can be one that
      # another account writes in, since WORDS_CACHE_DIR and XDG_CACHE_HOME both name it. Its name is
      # the call's own, so two writers in one process, two threads asking one dictionary for a sense,
      # cannot reach each other's file: a name the process shares had the second writer delete the
      # first's copy, and neither kept one.
      #
      # @param [String, nil] path The file to write.
      # @yieldparam [File] file The file to write to.
      # @return [true, false] Whether a copy was written.
      def write_whole(path, &block)
        return false if path.nil?

        FileUtils.mkdir_p(File.dirname(path))
        temporary = temporary_path(path)
        File.open(temporary, File::WRONLY | File::CREAT | File::EXCL | File::BINARY, 0o600, &block)
        replace(temporary, path)
        true
      rescue SystemCallError
        false # a dictionary that cannot be cached is read again next time, and nothing more
      ensure
        remove(temporary)
      end

      # The name a copy is written under before it is moved into place: the file's own, then the process
      # and the thread writing it, so that no two writers of one process share a name.
      #
      # @param [String] path The file the copy will be kept in.
      # @return [String] The name to write under.
      def temporary_path(path)
        "#{path}.#{Process.pid}.#{Thread.current.object_id}"
      end

      # Removes the temporary file one call made. A file already gone is the answer it wants: the cache
      # is read again next time rather than a lookup failing on the way out.
      #
      # @param [String, nil] path The file to remove.
      # @return [nil] Nothing.
      def remove(path)
        File.unlink(path) if path
      rescue SystemCallError
        nil
      end

      # Whether a table still describes the files it would be used for.
      #
      # @param [String] directory The directory holding a dictionary's data files.
      # @param [Hash] prefixes The table to check.
      # @return [true, false] Whether every position in the table lands where it should.
      def fits?(directory, prefixes)
        return false unless prefixes.is_a?(Hash) && !prefixes.empty?

        prefixes.all? do |pos, offsets|
          path = File.join(directory, "index.#{pos}")
          File.exist?(path) && fits_file?(path, offsets)
        end
      end

      private

      def fits_file?(path, offsets)
        File.open(path, "rb") do |file|
          offsets.all? do |key, offset|
            file.seek(offset)
            line = file.gets
            line&.start_with?(key)
          end
        end
      end

      # Renames over the copy already there. Windows refuses that rename, so the copy goes first.
      def replace(temporary, path)
        File.rename(temporary, path)
      rescue SystemCallError
        File.unlink(path) if File.exist?(path)
        File.rename(temporary, path)
      end

    end

  end

end
