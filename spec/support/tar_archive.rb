# frozen_string_literal: true

require "rubygems/package"
require "stringio"
require "zlib"

# Building an archive shaped as a release ships one, for the tests that read one.
module TarArchive
  def write_archive_at(path, members)
    File.open(path, "wb") { |file| write_tar(file, members) }
    path
  end

  def write_tar(file, members)
    Zlib::GzipWriter.wrap(file) do |gzip|
      Gem::Package::TarWriter.new(gzip) do |tar|
        members.each do |name, body|
          tar.add_file_simple(name, 0o644, body.bytesize) { |write| write.write(body) }
        end
      end
    end
  end
end

RSpec.configure { |config| config.include TarArchive }
