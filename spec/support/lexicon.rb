# frozen_string_literal: true

require "digest"

# Compares a whole dictionary with the answers an outside reader gave for it. The reader's answers
# are recorded once as a digest of each block of them, because the lexicon is a hundred thousand
# senses and the dictionary itself is not committed here; a digest that differs names the block it
# is in, and the senses in that block as this gem answers them.
#
# The recorder that writes a digest file is `spec/support/record_lexicon.py`, and the shape it
# writes is what this module answers: one line for each sense, then one for each lemma, then one for
# the count of each sense.
module Lexicon
  # How many senses one digest covers.
  SYNSET_BLOCK = 500
  # How many lemmas one digest covers.
  LEMMA_BLOCK = 1000
  # The data and index files a dictionary is read from.
  FILES = %w[noun verb adj adv].freeze
  # The character that separates the fields of a line, which no lemma, definition or example holds.
  FIELD = "\t"
  # The character that separates the entries inside one field.
  ENTRY = "\u001f"

  module_function

  # The lines of every sense in the dictionary, in the order of their ids.
  #
  # @param [Words::Wordnet] words The dictionary, opened.
  # @param [String] directory The directory its data files are in.
  # @return [Enumerator<String>] One line for each sense.
  def synset_lines(words, directory)
    Enumerator.new do |lines|
      synset_ids(directory).sort.each do |id|
        synset = words.synset(id)
        next if synset.nil?

        lines << sense_line(id, synset)
      end
    end
  end

  # The line one sense is compared by: its id, the definition it gives, the lemmas, the sense keys
  # and the examples, each field as this gem presents it.
  def sense_line(id, synset)
    [id, definition(synset.definition), synset.words, synset.sense_keys, synset.examples]
      .map { |field| Array(field).join(ENTRY) }.join(FIELD)
  end

  # The definition both readers are compared by: this gem cuts a gloss at its first example, and
  # the recording's reader gives the gloss whole, so the same cut is made to the reader's answer.
  def definition(text)
    Words::Gloss.definition(text)
  end

  # The senses a dictionary holds, as the data files name them: the type letter the file writes,
  # and the byte offset it sits at.
  #
  # @param [String] directory The directory the data files are in.
  # @return [Array<String>] The ids.
  def synset_ids(directory)
    FILES.flat_map do |part|
      path = File.join(directory, "data.#{part}")
      next [] unless File.exist?(path)

      File.readlines(path, mode: "rb").filter_map { |line| sense_id_of(line) }
    end
  end

  # The id of a data file's line, or nil for the licence the file begins with.
  def sense_id_of(line)
    return nil unless line.match?(/\A\d{8} /)

    fields = line.split(" ")
    "#{fields[2]}#{fields[0]}"
  end

  # The line each lemma is compared by: the lemma, and the senses a lookup of it answers.
  #
  # @param [Words::Wordnet] words The dictionary, opened.
  # @param [String] directory The directory its data files are in.
  # @return [Enumerator<String>] One line for each lemma.
  def lemma_lines(words, directory)
    Enumerator.new do |lines|
      lemmas(directory).sort.each do |lemma|
        homographs = words.find(lemma)
        next if homographs.nil?

        lines << [lemma, sense_ids_of(homographs)].join(FIELD)
      end
    end
  end

  # The line each sense is compared by for its count: its id, and how often its senses were tagged.
  #
  # A reading of the dictionary's own sense index, over every sense the data files name. A sense no
  # key ever counted answers nothing, which is the gem's nil rather than a count of zero. Which count
  # a word is given when it is reached through another base form is a rule of the dictionary's rather
  # than a reading of its files, and is compared by `spec/frequency_lookup_spec.rb` for the words it
  # records instead.
  #
  # @param [Words::Wordnet] words The dictionary, opened.
  # @param [String] directory The directory its data files are in.
  # @return [Enumerator<String>] One line for each sense.
  def count_lines(words, directory)
    Enumerator.new do |lines|
      synset_ids(directory).map { |id| id.sub(/\As/, "a") }.uniq.sort.each do |id|
        lines << [id, words.synset(id)&.frequency].join(FIELD)
      end
    end
  end

  # The ids of the senses a lemma is in, as the index names them: a satellite adjective is listed
  # by the letter its file writes, "s", and named by a lookup under the adjectives' letter, "a", so
  # both readers are compared by the one the index writes.
  def sense_ids_of(homographs)
    homographs.synset_ids.map { |id| id.sub(/\As/, "a") }.uniq.sort.join(",")
  end

  # Every lemma a dictionary's index files name, once each, in the spelling the index writes it.
  #
  # @param [String] directory The directory the index files are in.
  # @return [Array<String>] The lemmas.
  def lemmas(directory)
    FILES.flat_map do |part|
      path = File.join(directory, "index.#{part}")
      next [] unless File.exist?(path)

      # A lemma may hold a letter that is not ASCII, and a term is asked for as characters rather
      # than bytes: the index is read as the characters it is written in.
      File.readlines(path, encoding: "UTF-8").filter_map { |line| line.split(" ").first if line.match?(/\A\S+ /) }
    end.uniq
  end

  # The digest of each block of lines.
  #
  # @param [Enumerable<String>] lines The lines, in their canonical order.
  # @param [Integer] size How many lines one digest covers.
  # @return [Array<String>] The digests, in order.
  def digests(lines, size)
    lines.each_slice(size).map { |block| Digest::SHA256.hexdigest("#{block.join("\n")}\n") }
  end

  # Which blocks of a recorded digest this gem's lines disagree with, each as one line naming the
  # block and the senses or lemmas in it, or one line naming the two counts when they hold a
  # different number of them.
  #
  # @param [Hash] recorded The digest as the recorder wrote it: its count, its block size and its
  #   digests.
  # @param [Array<String>] lines The lines this gem answers, in their canonical order.
  # @param [String] label What one line is, for the report: "sense" or "lemma".
  # @return [Array<String>] The disagreements, empty when there are none.
  def differences(recorded, lines, label: "sense")
    unless recorded["count"] == lines.length
      return ["#{recorded['count']} #{label}s were recorded and #{lines.length} were answered"]
    end

    size = recorded.fetch("block")
    found = digests(lines, size)
    recorded.fetch("digests").each_with_index.filter_map do |digest, index|
      next if found[index] == digest

      block = lines[index * size, size]
      disagreement(label: label, index: index, of: found.length, block: block)
    end
  end

  # One block of answers that differ, as the line that names it: how many blocks there are, which
  # one it is, and the first and last sense or lemma in it.
  def disagreement(label:, index:, of:, block:)
    "#{label}s #{index + 1} of #{of} differ: #{block.length} of them, " \
      "#{names_of(block).first} to #{names_of(block).last}"
  end

  # The id or the lemma each line of a block is of.
  def names_of(block)
    block.map { |line| line.split(FIELD).first }
  end
end
