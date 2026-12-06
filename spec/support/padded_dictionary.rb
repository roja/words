# frozen_string_literal: true

# A copy of the fixture dictionary laid out the way a WordNet data file is: each synset sits at
# the byte offset its id names, so a read that seeks to an offset lands on the synset it asked
# for. The committed fixture holds only the lines the suite reads, so the space the synsets it
# leaves out would have taken is written again here, in a temporary directory, rather than
# stored.
module PaddedDictionary
  # The synsets the fixture holds, which are the ones a lookup or a read can reach.
  def self.for_fixture
    @for_fixture ||= begin
      directory = Dir.mktmpdir("words-padded")
      at_exit { FileUtils.remove_entry(directory) if File.directory?(directory) }
      source = File.expand_path("../fixtures/wordnet", __dir__)
      FileUtils.cp_r("#{source}/.", directory)
      %w[noun verb adj adv].each { |pos| pad(File.join(directory, "data.#{pos}")) }
      directory
    end
  end

  # Writes a data file's entries at the offsets they name, keeping the notice at its head.
  def self.pad(path)
    return unless File.exist?(path)

    notice, entries = File.readlines(path, mode: "rb").partition { |line| !line.match?(/\A\d{8} /) }

    File.open(path, "wb") do |file|
      notice.each { |line| file.write(line) }
      write_at_offsets(file, entries, notice.sum(&:bytesize))
    end
  end

  # Writes the entries of a data file at the offsets they name, filling each gap with the space
  # the synsets this extract leaves out would have taken.
  def self.write_at_offsets(file, entries, position)
    entries.each do |line|
      offset = line.to_i
      if offset > position
        file.write(" " * (offset - position))
        position = offset
      end
      file.write(line)
      position += line.bytesize
    end
  end
end
