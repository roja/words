# frozen_string_literal: true

require "fileutils"
require "tmpdir"

# A dictionary of two senses, each of which names the other as its hypernym: the smallest cycle a
# hypernym climb can meet. A walk that climbs from either of them would never reach a root, so the
# examples that read a cycle read this one, and the walks added beside them can read it too.
#
# The two senses sit at the offsets their ids name, at the head of the data file, so a read that
# seeks to an offset lands on the sense it asked for. The index file holds Princeton WordNet 3.0's
# notice and no entries, which is what names the edition of a dictionary with no word to look up.
module CyclicDictionary
  # The id of the first sense, which sits at the head of the data file.
  FIRST_ID = "n00000000"
  # The lemma of each sense, in the order the data file writes them.
  LEMMAS = %w[tangle knot].freeze

  module_function

  # The dictionary, written once for the whole run. Each file is written as bytes, since a sense is
  # found by seeking to the byte offset its id names: a system that writes text with a carriage
  # return before the newline would put the second sense at another offset than the one its id
  # names.
  #
  # @return [String] The directory its files are in.
  def for_examples
    @for_examples ||= begin
      directory = Dir.mktmpdir("words-cyclic")
      at_exit { FileUtils.remove_entry(directory) if File.directory?(directory) }
      File.open(File.join(directory, "data.noun"), "wb") { |file| file.write(data_lines.join) }
      File.open(File.join(directory, "index.noun"), "wb") { |file| file.write(notice.join) }
      directory
    end
  end

  # The lines of the data file: each sense names the other as its only hypernym, and the second
  # sense sits where the first ends, which is the offset its id names.
  #
  # @return [Array<String>] The lines.
  def data_lines
    [line(0, LEMMAS.first, second_offset), line(second_offset, LEMMAS.last, 0)]
  end

  # Where the second sense sits in the data file, which is where the first of the two lines ends.
  #
  # @return [Integer] The offset.
  def second_offset
    line(0, LEMMAS.first, 0).bytesize
  end

  # The id of the second sense, which is its offset.
  #
  # @return [String] The id, such as "n00000096".
  def second_id
    format("n%08d", second_offset)
  end

  # One line of the data file, at the offset its id names, with one hypernym pointer.
  #
  # @param [Integer] offset The offset the sense sits at.
  # @param [String] lemma The word the sense holds.
  # @param [Integer] hypernym_offset The offset of the sense it names as its hypernym.
  # @return [String] The line.
  def line(offset, lemma, hypernym_offset)
    format("%<offset>08d 01 n 01 %<lemma>s 0 001 @ %<hypernym>08d n 0000 | " \
           "one of a pair of senses which name each other\n",
           offset: offset, lemma: lemma, hypernym: hypernym_offset)
  end

  # Princeton WordNet 3.0's notice, as the fixture dictionary carries it, which says which edition
  # the directory holds. A line ending a checkout converted is written back as the one the format
  # uses.
  #
  # @return [Array<String>] The lines of the notice.
  def notice
    File.readlines(File.expand_path("../fixtures/wordnet/index.noun", __dir__), mode: "rb")
        .grep(/\A\s+\d+ /).map { |line| line.sub(/\r\n\z/, "\n") }
  end
end
