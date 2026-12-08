# frozen_string_literal: true

require "zlib"

module Words
  module Data

    # A zip archive, read for the few members a release is installed from.
    #
    # Ruby's standard library reads tar.gz and not zip, and this gem has no runtime dependency, so
    # the part of the format a release needs is read here: the central directory at the end of the
    # file, one local header per member, and the deflate stream between them. A member this cannot
    # read is refused rather than guessed at: an entry that is stored or deflated is read, and
    # anything else (zip64's sizes, an unknown compression method) says what it is and stops.
    class Zip

      # The bytes that begin the record a zip ends with.
      EOCD = "PK\x05\x06".b
      # The bytes that begin a central directory header.
      CENTRAL = "PK\x01\x02".b
      # The bytes that begin a local file header.
      LOCAL = "PK\x03\x04".b
      # The way a member's bytes are packed when they are stored as they are.
      STORED = 0
      # The way a member's bytes are packed when they are deflated.
      DEFLATED = 8
      # The end of the central directory record, without a comment: its signature and seven fields.
      EOCD_SIZE = 22
      # A central directory header, up to the name: the fixed part is 46 bytes.
      CENTRAL_SIZE = 46
      # A local file header, up to the name.
      LOCAL_SIZE = 30
      # A central directory header up to the name: signature, five 16-bit fields, the crc and two
      # sizes, then five more 16-bit fields, the external attributes and the local header's offset.
      CENTRAL_FORMAT = "VvvvvvvVVVvvvvvVV"
      # The size a zip64 entry writes where a 32-bit size would go.
      ZIP64 = 0xFFFFFFFF

      # One member: where its bytes are, how they are packed, and what it holds when unpacked. The
      # members are not named `method` and `size`, which Struct defines and would be shadowed.
      Entry = Struct.new(:name, :compression, :packed_bytes, :bytes, :offset, keyword_init: true)

      # Whether a file is a zip, which is the first two bytes of one.
      #
      # @param [String] path The file.
      # @return [true, false]
      def self.packed_as_zip?(path)
        File.binread(path, 2) == "PK"
      end

      # @param [String] path The archive.
      def initialize(path)
        @path = path
        @bytes = File.binread(path)
      end

      # The members the archive holds, in the order its central directory gives them.
      #
      # @return [Array<Entry>]
      # @raise [BadWordnetDataset] If the archive is not a zip, or one entry is a shape this cannot read.
      def entries
        @entries ||= read_central_directory
      end

      # The bytes of one member.
      #
      # @param [Entry] entry The member.
      # @return [String] Its bytes.
      def read(entry)
        packed = packed_bytes(entry)
        unpacked = unpack(entry, packed)
        return unpacked if unpacked.bytesize == entry.bytes

        raise refused(entry, "it unpacks to #{unpacked.bytesize} bytes and its directory says #{entry.bytes}")
      end

      # Yields each member's name and bytes, which is the shape the tar reader already answers in.
      def each_member
        entries.each { |entry| yield entry.name, read(entry) }
      end

      private

      # The bytes a member carries as they are stored, taken from where its own header says they
      # begin: after the header, its name and its extra field.
      def packed_bytes(entry)
        header = local_header(entry)
        name_length, extra_length = header.byteslice(26, 4).unpack("vv")
        start = entry.offset + LOCAL_SIZE + name_length + extra_length
        packed = @bytes.byteslice(start, entry.packed_bytes)
        return packed if packed&.bytesize == entry.packed_bytes

        raise refused(entry, "its bytes are not all there")
      end

      def local_header(entry)
        header = @bytes.byteslice(entry.offset, LOCAL_SIZE)
        return header if header&.start_with?(LOCAL)

        raise refused(entry, "it begins no member")
      end

      def unpack(entry, packed)
        case entry.compression
        when STORED then packed
        when DEFLATED then inflate(packed)
        else raise refused(entry, "it is compressed in a way this does not read (#{entry.compression})")
        end
      end

      def inflate(packed)
        Zlib::Inflate.new(-Zlib::MAX_WBITS).inflate(packed)
      rescue Zlib::Error => e
        raise BadWordnetDataset, "#{@path}: a member does not inflate: #{e.message}"
      end

      # The central directory, which is what says where every member begins and how big it is. It is
      # read from the end of the file, where a zip writes it, so a member's own header is needed only
      # for the length of its name and its extra field.
      def read_central_directory
        found = @bytes.rindex(EOCD)
        raise not_a_zip unless found

        record = @bytes.byteslice(found, EOCD_SIZE)
        _signature, _disk, _directory, _here, total, _size, offset = record.unpack("VvvvvVVv")
        raise not_a_zip unless @bytes.byteslice(offset, 4) == CENTRAL

        walk(offset, total)
      end

      # One pass over the central directory: every member's name, method, sizes and where its own
      # header begins.
      def walk(offset, count)
        Array.new(count) do
          entry, offset = at(offset)
          entry
        end
      end

      # One central directory entry, and where the next one begins.
      def at(offset)
        header = @bytes.byteslice(offset, CENTRAL_SIZE)
        raise not_a_zip unless header&.start_with?(CENTRAL)

        fields = header.unpack(CENTRAL_FORMAT)
        [entry_of(fields, offset), offset + CENTRAL_SIZE + fields[10] + fields[11] + fields[12]]
      end

      def entry_of(fields, offset)
        name = @bytes.byteslice(offset + CENTRAL_SIZE, fields[10])
        raise zip64(name) if [fields[8], fields[9]].include?(ZIP64)

        Entry.new(name: name, compression: fields[4], packed_bytes: fields[8], bytes: fields[9],
                  offset: fields[16])
      end

      def not_a_zip
        BadWordnetDataset.new("#{@path} is not a zip archive: it carries no central directory to read")
      end

      def zip64(name)
        BadWordnetDataset.new("#{@path}: #{name} is written with zip64's sizes, which this does not read")
      end

      def refused(entry, why)
        BadWordnetDataset.new("#{@path}: #{entry.name} cannot be read: #{why}")
      end

    end

  end
end
