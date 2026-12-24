# frozen_string_literal: true

require "digest"
require "fileutils"
require "zlib"

module Words

  # The table a dictionary's senses are read from: one fixed-width record a sense, sorted by the part
  # of speech and the offset of the synset it belongs to, so that a synset's senses are found by a
  # binary search rather than by reading every line of `index.sense`.
  #
  # The table is built from `index.sense`, and the counts an edition leaves at zero are filled from
  # the `cntlist` beside it while it is built. It is kept beside the lookup index, one copy for each
  # dictionary, and checked against the files before it is used: a copy that no longer describes them
  # is built again rather than answered from.
  #
  # A record does not hold a sense key. It holds where its line sits in `index.sense`, so reading a
  # key costs one seek rather than the whole file, and reading a count costs no read at all.
  class SenseTable

    # What a copy begins with. Change it with the layout, so that older copies are built again.
    MAGIC = "words-sense-3\n"
    # The index a copy is built from, which the digest names by its size and time. The `cntlist` its
    # counts are filled from is not here: that one is named by its content, since a rebuild can leave
    # its size and its time where they were (#fingerprint).
    FILES = %w[index.sense].freeze
    # The width of one record: the letter, the offset, the sense number, the count, and the position
    # of the sense's line in `index.sense`.
    WIDTH = 15
    # The layout of a record, big-endian, so that sorting the packed records sorts them by the pair.
    RECORD = "a1NnNN"
    # How many of a copy's own positions are read back from the file before it is used. The check
    # costs a seek each, where the read it saves costs the whole index.
    SAMPLES = 16

    class << self

      # The table of the dictionary in the directory given: the copy kept for it when that copy still
      # describes the files, and one built now otherwise.
      #
      # @param [String] directory The directory holding the dictionary's data files.
      # @return [SenseTable] The table.
      def open(directory)
        path = cache_path(directory)
        (path && read(path, directory)) || build(directory, path)
      end

      # The table kept for a dictionary, or nil when there is none to use: none kept, none that can
      # be read, or one built from files that have moved since.
      #
      # @param [String, nil] path The file the copy is kept in.
      # @param [String] directory The directory holding the dictionary's data files.
      # @return [SenseTable, nil] The table, or nil when the copy cannot be used.
      def read(path, directory)
        return nil unless path && File.exist?(path)

        data = File.binread(path)
        return nil unless data.start_with?(MAGIC)

        cursor = Cursor.new(data, MAGIC.bytesize)
        header = checked_header(cursor, directory)
        return nil unless header

        _samples, at, ordered = header
        new(directory, data.byteslice(at..).to_s, ordered: ordered)
      rescue SystemCallError, IOError
        nil
      end

      # Builds the table from a dictionary's `index.sense`, keeping a copy of it at the path given.
      #
      # @param [String] directory The directory holding the dictionary's data files.
      # @param [String, nil] path The file to keep a copy in, or nil to keep none.
      # @return [SenseTable] The table.
      def build(directory, path = nil)
        records, samples, ordered = Builder.new(directory).records
        new(directory, records, ordered: ordered).tap { |table| table.keep(path, samples) }
      end

      # A digest of the files a copy's counts are read from: the index it is built from, by its name,
      # size and time, and the `cntlist` beside it, by its content.
      #
      # The sample check reads positions back out of `index.sense` alone, and a copy rebuilt with new
      # counts rewrites the `cntlist` and leaves the index as it was, so nothing in the index moves:
      # the digest is what says a copy was built before that rebuild. The list is read whole rather
      # than named by its size and time, because a rebuild can leave both where they were: two writes
      # a few microseconds apart are one instant to the clock, which on Windows ticks every 15 ms.
      # Nothing else checks the counts in that file, where the index has its samples.
      #
      # It is a CRC-32 of the content rather than a cryptographic digest, because this is read at the
      # first sense of every process: 911,244 bytes cost about a millisecond to read and checksum by
      # `Zlib.crc32`, where SHA-256 of them costs five to nine. What 32 bits promise is narrower, and
      # worth saying: two different lists share a checksum with a chance of one in 4.3 billion a
      # comparison, and a copy built before a rebuild it collides with answers every count from
      # before it. The samples still check every position, so what a collision can pass off is a
      # count, never a sense.
      #
      # @param [String] directory The directory holding the dictionary's data files.
      # @return [String] The digest, as hexadecimal.
      def fingerprint(directory)
        list = File.join(directory, "cntlist")
        content = File.exist?(list) ? format("%08x", checksum_of(list)) : "none"
        "#{IndexCache.fingerprint(directory, FILES)}:#{content}"
      end

      # The file a dictionary's table is kept in, or nil when this program keeps no cache. One copy
      # is kept for each dictionary, and the name holds a digest of its directory.
      #
      # @param [String] directory The directory holding the dictionary's data files.
      # @return [String, nil] The path, or nil for none.
      def cache_path(directory)
        base = IndexCache.default_dir
        return nil if base.nil?

        File.join(base, "sense-#{directory_digest(directory)}.bin")
      end

      # A digest of the directory a table belongs to, which names its copy. It is of the path and
      # nothing else: one dictionary keeps one copy, so a table built again replaces it rather than
      # leaving the copy of the index it was built from beside it. A digest of the files instead
      # would name a second copy whenever a file changed, and the first would never be removed.
      #
      # @param [String] directory The directory holding the dictionary's data files.
      # @return [String] The digest, as hexadecimal.
      def directory_digest(directory)
        Digest::SHA256.hexdigest(File.expand_path(directory.to_s))[0, 32]
      end

      private

      # The CRC-32 of a file's content, read in blocks so that a long list is never held whole: the
      # peak of the process that builds a table is a figure the claim states.
      #
      # @param [String] path The file to read.
      # @return [Integer] The checksum.
      def checksum_of(path)
        checksum = 0
        File.open(path, "rb") do |file|
          while (block = file.read(65_536))
            checksum = Zlib.crc32(block, checksum)
          end
        end
        checksum
      end

      # The header a copy was written with, or nil where the copy no longer describes the files it
      # was built from: the digest of those files is not the one it was written with, or a position
      # it samples no longer lands on the line it read.
      #
      # @return [Array(Array, Integer, true, false), nil] The samples, where the records begin, and
      #   whether the index was in key order.
      def checked_header(cursor, directory)
        return nil unless cursor.bytes(cursor.number) == fingerprint(directory)

        ordered = cursor.bytes(1) == "1"
        samples = Array.new(cursor.number) { read_sample(cursor) }
        fits?(directory, samples) ? [samples, cursor.at, ordered] : nil
      end

      # One sample: the position of a line, and the key that line begins with.
      def read_sample(cursor)
        position = cursor.number
        [position, cursor.bytes(cursor.bytes(1).unpack1("C"))]
      end

      # Whether every sample a copy holds still lands on a line that begins with its key.
      def fits?(directory, samples)
        path = File.join(directory, "index.sense")
        return false if samples.empty? || !File.exist?(path)

        File.open(path, "rb") do |file|
          samples.all? { |position, key| lands_on?(file, position, key) }
        end
      rescue SystemCallError, IOError
        false
      end

      # Whether the line at a position begins with the key a sample recorded.
      def lands_on?(file, position, key)
        file.seek(position)
        line = file.gets
        !line.nil? && line.start_with?(key)
      end

    end

    # Reads the fields of a copy one at a time, and knows where it has read to.
    class Cursor

      # @return [Integer] Where the cursor has read to.
      attr_reader :at

      # @param [String] data The copy.
      # @param [Integer] at The byte the cursor begins at.
      def initialize(data, at)
        @data = data
        @at = at
      end

      # The next big-endian 32-bit number.
      #
      # @return [Integer] The number.
      def number
        @at += 4
        @data.byteslice(@at - 4, 4).to_s.unpack1("N").to_i
      end

      # The next bytes, of the length given.
      #
      # @param [Integer] length How many bytes.
      # @return [String] The bytes.
      def bytes(length)
        @at += length
        @data.byteslice(@at - length, length).to_s
      end

    end

    # Builds a table from a dictionary's `index.sense`: one record a sense, sorted by part of speech
    # and offset, with the counts an edition leaves at zero filled from the `cntlist` beside it.
    class Builder

      # @param [String] directory The directory holding the dictionary's data files.
      def initialize(directory)
        @directory = directory
        @path = File.join(directory, "index.sense")
      end

      # Whether the file was read in key order, as the scan that builds the records saw it.
      #
      # @return [true, false] Whether every line's key was at or above the one before it.
      attr_reader :ordered

      # The records of the dictionary, packed and sorted, a sample of the lines they came from, and
      # whether the file is written in key order.
      #
      # @return [Array(String, Array<Array>, true, false)] The records, the samples a check of them
      #   reads, and the order of the keys.
      def records
        return ["", [], true] unless File.exist?(@path)

        packed = packed_all.sort!
        [packed.join, sample_of(packed), ordered]
      end

      private

      # Every line of the index as a record, in the order the file holds them, noting whether the
      # keys come in order as the file is read.
      def packed_all
        counts = counts_in
        position = 0
        @previous_key = ""
        @ordered = true
        File.foreach(@path, mode: "rb").filter_map do |line|
          fields = line.split(" ")
          note_order(fields.first) if fields.size >= 2
          packed(fields, position, counts).tap { position += line.bytesize }
        end
      end

      # Notes that the index is out of key order, when a line is written with a key below the one
      # before it, and keeps the key for the line after to compare with.
      def note_order(key)
        return if key.nil?

        @ordered = false if key < @previous_key
        @previous_key = key
      end

      # One line of the index, as the fields it was split into, as a record, or nil for a line that
      # is not a sense.
      def packed(fields, position, counts)
        key, offset, number, count = fields
        return nil if key.nil? || offset.nil?

        letter = SenseIndex::LETTER_OF[SenseIndex.pos_of(key)]
        return nil if letter.nil?

        [letter, offset.to_i, number.to_i, counted(key, count.to_i, counts), position].pack(RECORD)
      end

      # The count of a sense, or the one a cntlist carries for it where the index gives none.
      def counted(key, count, counts)
        return count unless count.zero?

        counts.fetch(key, 0)
      end

      # A sample of the records, spread through the table, each with the key its line begins with, so
      # that a check of them touches the whole file rather than one corner of it.
      def sample_of(records)
        step = records.size / SAMPLES
        return [] if step.zero?

        File.open(@path, "rb") do |file|
          Array.new(SAMPLES) do |number|
            _letter, _offset, _number, _count, position = records[number * step].unpack(RECORD)
            file.seek(position)
            [position, file.gets.to_s.split(" ").first.to_s]
          end
        end
      end

      # The counts a cntlist holds, by sense key.
      def counts_in
        path = File.join(@directory, "cntlist")
        return {} unless File.exist?(path)

        counts = {}
        File.foreach(path) do |line|
          count, key, = line.split
          counts[key] = count.to_i if key
        end
        counts
      end

    end

    # @param [String] directory The directory holding the dictionary's data files.
    # @param [String] data The records, sorted, each of SenseTable::WIDTH bytes.
    def initialize(directory, data, ordered: true)
      @directory = directory
      @data = data
      @ordered = ordered
    end

    # Whether the `index.sense` this table was built from is written in key order. A key the table
    # does not hold is answered nil by a search of an index in order, and only an index out of
    # order is read through to find it. An index that is not in order, which an extract of a
    # dictionary can be, is remembered here so that the question is answered without reading the
    # file again.
    #
    # @return [true, false] Whether the index is in key order.
    def ordered?
      @ordered
    end

    # How many senses the table holds.
    #
    # @return [Integer] The count.
    def size
      @data.bytesize / WIDTH
    end

    # The senses of a synset, in the order the dictionary numbers them.
    #
    # A sense the concordance never tagged is written as a count of zero in `index.sense` and in the
    # `cntlist` beside it, and no count of zero is ever written for a sense it did tag, so a zero
    # there is the record that no count exists rather than a count of none. It is answered as nil.
    #
    # @param [String] letter The part of speech letter the senses are kept under.
    # @param [Integer] offset The offset of the synset in its data file.
    # @return [Array<Hash>] The senses, each with its key, its number and its count, or nil.
    def senses(letter, offset)
      found = records(letter, offset)
      return [] if found.empty?

      keys = keys_at(found.map { |_number, _count, position| position })
      found.each_with_index.map do |(number, count, _position), index|
        { "key" => keys[index], "number" => number, "count" => count.zero? ? nil : count }
      end
    end

    # Keeps a copy of the table at the path given, with the samples a check of it needs.
    #
    # A cache is a convenience, so a write the file system refuses is passed over: the table is built
    # again by the next program that opens the dictionary.
    #
    # @param [String, nil] path The file to keep the copy in.
    # @param [Array<Array>] samples The positions and keys a check reads back.
    # @return [true, false] Whether a copy was kept.
    def keep(path, samples)
      IndexCache.write_whole(path) do |file|
        file.write("#{MAGIC}#{header_of(samples)}#{@data}")
      end
    end

    private

    # The records of one synset: the run that begins at the pair searched for, in the order the
    # index file holds them.
    #
    # The records are sorted by the sense number and then the count, and a synset's lemmas usually
    # share their number, so the sorted run is not the file's order. A reader that scans the file
    # answers in the file's order, and so does this one: sorting by where each record's line sits
    # costs the few comparisons a synset's own senses need.
    def records(letter, offset)
      at = search(letter, offset)
      found = []
      while at < size
        record = @data.byteslice(at * WIDTH, WIDTH)
        break unless record.byteslice(0, 1) == letter && record.byteslice(1, 4).unpack1("N") == offset

        _letter, _offset, number, count, position = record.unpack(RECORD)
        found << [number, count, position]
        at += 1
      end
      found.sort_by! { |_number, _count, position| position }
    end

    # The first record at or after the pair given, by binary search on the sorted records.
    def search(letter, offset)
      wanted = "#{letter}#{[offset].pack('N')}"
      (0...size).bsearch { |at| (@data.byteslice(at * WIDTH, 5) <=> wanted) >= 0 } || size
    end

    # The keys of the senses at the positions given, read from the index one seek each.
    def keys_at(positions)
      File.open(File.join(@directory, "index.sense"), "rb") do |file|
        positions.map do |position|
          file.seek(position)
          file.gets.to_s.split(" ").first.to_s
        end
      end
    end

    # The header as the bytes of a copy: the digest of the files its counts were read from, whether
    # the index is written in key order, how many samples follow, and then a position and the key
    # the line there begins with, for each.
    def header_of(samples)
      digest = self.class.fingerprint(@directory)
      [digest.bytesize].pack("N") << digest << (@ordered ? "1" : "0") <<
        [samples.size].pack("N") <<
        samples.map { |position, key| [position, key.bytesize, key].pack("NCa*") }.join
    end

  end

end
