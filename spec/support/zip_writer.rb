# frozen_string_literal: true

require "zlib"

# A zip archive written for an example: the central directory, one local header per member, and the
# deflate stream between them, which is the part of the format this gem reads.
#
# A committed archive would be a binary file no one can read in a diff, and the shape a test needs is
# four members, so it is written here. Both ways a member can be packed are available, since a zip
# may hold either.
module ZipWriter

  EOCD = "PK\x05\x06".b
  CENTRAL = "PK\x01\x02".b
  LOCAL = "PK\x03\x04".b
  STORED = 0
  DEFLATED = 8

  module_function

  # Writes an archive.
  #
  # @param [String] path Where to write it.
  # @param [Hash{String => String}] members The body of each member, keyed by its name in the archive.
  # @param [Boolean] deflate Whether to deflate each member or store it as it is.
  # @return [String] The path written.
  def write(path, members, deflate: true)
    body = +"".b
    directory = +"".b

    members.each { |name, content| add(body, directory, name, content, deflate) }

    File.binwrite(path, body + directory + end_record(directory, members.length, body.bytesize))
    path
  end

  # One member: its local header and bytes, then its entry in the central directory, which names
  # where the local header began.
  def add(body, directory, name, content, deflate)
    content = content.b
    packed = deflate ? raw_deflate(content) : content
    method = deflate ? DEFLATED : STORED
    offset = body.bytesize
    body << local_header(name, content, packed, method)
    directory << central_header(name, content, packed, method, offset)
  end

  # Deflate, as a zip stores it: the raw stream, without zlib's own header.
  def raw_deflate(content)
    deflater = Zlib::Deflate.new(Zlib::DEFAULT_COMPRESSION, -Zlib::MAX_WBITS)
    deflater.deflate(content, Zlib::FINISH)
  ensure
    deflater&.close
  end

  def local_header(name, content, packed, method)
    [LOCAL, 20, 0, method, 0, 0, Zlib.crc32(content), packed.bytesize, content.bytesize,
     name.bytesize, 0].pack("a4vvvvvVVVvv") + name.b + packed
  end

  def central_header(name, content, packed, method, offset)
    [CENTRAL, 20, 20, 0, method, 0, 0, Zlib.crc32(content), packed.bytesize, content.bytesize,
     name.bytesize, 0, 0, 0, 0, 0, offset].pack("a4vvvvvvVVVvvvvvVV") + name.b
  end

  # The record a zip ends with: how many members there are, how big the directory is, and where it
  # begins, which is after every member's own bytes.
  def end_record(directory, count, offset)
    [EOCD, 0, 0, count, count, directory.bytesize, offset, 0].pack("a4vvvvVVv")
  end

end
