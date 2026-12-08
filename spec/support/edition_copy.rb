# frozen_string_literal: true

# One copy of an edition, and whether it holds its counts where the tier's recording read them.
#
# A recording of the counts is a recording of one copy: the whole-lexicon tier compares a dictionary
# with that recording, so it can only speak for a copy whose counts are in the same file. Open
# English WordNet 2025's release writes every sense's count as zero in `index.sense` and ships no
# `cntlist`; the data gem for the same edition leaves the index at zero and carries the counts in a
# `cntlist` beside it, which the gem fills a zero from (`Words::SenseTable::Builder#counted`). The
# two copies answer differently, so comparing the data gem's copy with a recording of the release
# names every sense a disagreement when the difference is the copy (#46 on the reference side).
module EditionCopy

  module_function

  # The first sense whose count its index writes as zero and a `cntlist` beside it carries, as the
  # key and the count, or nil where the index's own counts are the whole of them.
  #
  # @param [String] directory The directory holding the dictionary's data files.
  # @return [Array(String, Integer), nil] The key, and the count the `cntlist` gives it.
  def counts_outside_the_index(directory)
    list = File.join(directory, "cntlist")
    index = File.join(directory, "index.sense")
    return nil unless File.exist?(list) && File.exist?(index)

    carried = carried_counts(list)
    File.foreach(index, mode: "rb") do |line|
      key, _offset, _number, count = line.split(" ")
      return [key, carried[key]] if key && carried[key].to_i.positive? && count.to_i.zero?
    end

    nil
  end

  # The counts a `cntlist` holds, by the sense key each belongs to. The file writes the count first.
  #
  # @param [String] path The path of the `cntlist`.
  # @return [Hash{String => Integer}] The count of each key.
  def carried_counts(path)
    counts = {}
    File.foreach(path, mode: "rb") do |line|
      count, key, = line.split(" ")
      counts[key] = count.to_i if key
    end
    counts
  end

end
