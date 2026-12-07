# frozen_string_literal: true

require "digest"

# Compares a whole dictionary with the answers an outside reader gave for it. The reader's answers
# are recorded once as a digest of each block of them, because the lexicon is a hundred thousand
# senses and the dictionary itself is not committed here; a digest that differs names the block it
# is in, and the senses in that block as this gem answers them.
#
# The recorder that writes a digest file is `spec/support/record_lexicon.py`, and the shape it
# writes is what this module answers: one line for each sense, then one for each lemma, then one
# for each form the exception lists name, then one for the count of each sense, then one for each
# sense's relations.
module Lexicon
  # The reader the recording was made with, as each block names it. It is written here as well as in
  # the recorder so that a block recorded from another reader cannot pass as this one's; a reader's
  # upgrade is one edit in each place, and a recording.
  READER = "NLTK 3.10.4 WordNetCorpusReader"
  # How many senses one digest covers.
  SYNSET_BLOCK = 500
  # How many lemmas one digest covers.
  LEMMA_BLOCK = 1000
  # How many senses one digest of relations covers.
  RELATION_BLOCK = 500
  # The data and index files a dictionary is read from.
  FILES = %w[noun verb adj adv].freeze
  # The character that separates the fields of a line, which no lemma, definition or example holds.
  FIELD = "\t"
  # The character that separates the entries inside one field.
  ENTRY = "\u001f"
  # The reader's names for the pointer types it answers on a lemma as well as on a sense. The files
  # write a pointer against a word of each sense rather than against the senses themselves, and the
  # reader shows such a pointer on the lemma, so a type outside this list is a pointer the reader
  # answers only where the files write it between two senses.
  LEMMA_NAMES = %w[antonyms derivationally_related_forms pertainyms also_sees topic_domains
                   in_topic_domains region_domains in_region_domains usage_domains
                   in_usage_domains].freeze

  # The reader's own name for each pointer type this gem builds, since a relation line is recorded
  # under the reader's name: the pointer types the data files write, and the name NLTK 3.10.4
  # answers one by. `participle_of_verb` is absent because the reader has no answer for it, and a
  # type this table does not name is a pointer nothing can be asked about.
  RELATION_NAMES = {
    hypernym: "hypernyms", hyponym: "hyponyms", instance_hypernym: "instance_hypernyms",
    instance_hyponym: "instance_hyponyms", part_holonym: "part_holonyms",
    substance_holonym: "substance_holonyms", member_holonym: "member_holonyms",
    part_meronym: "part_meronyms", substance_meronym: "substance_meronyms",
    member_meronym: "member_meronyms", attribute: "attributes", entailment: "entailments",
    cause: "causes", verb_group: "verb_groups", similar_to: "similar_tos", see_also: "also_sees",
    domain_of_synset_topic: "topic_domains", domain_of_synset_region: "region_domains",
    domain_of_synset_usage: "usage_domains", member_of_this_domain_topic: "in_topic_domains",
    member_of_this_domain_region: "in_region_domains",
    member_of_this_domain_usage: "in_usage_domains", antonym: "antonyms",
    derivationally_related_form: "derivationally_related_forms", pertainym: "pertainyms"
  }.freeze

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
      index_ids(directory).each do |id|
        lines << [id, words.synset(id)&.frequency].join(FIELD)
      end
    end
  end

  # The line each lemma is compared by for its frequency: the lemma, and how often it was tagged.
  #
  # A reading of the dictionary's own count list, over every lemma its index names, and the one block
  # that compares a count rather than an answer the dictionary gives directly. A word reached through
  # another base form is given the base form's counts in the part of speech it was reached for, since
  # a count hangs from a sense key and the sense answered is the base's: 861 of Princeton WordNet
  # 3.0's index lemmas and 628 of Open English WordNet 2025's are also forms the exception lists
  # name, and a lemma the count list never counted answers nothing, which is the gem's nil.
  #
  # @param [Words::Wordnet] words The dictionary, opened.
  # @param [String] directory The directory its data files are in.
  # @return [Enumerator<String>] One line for each lemma.
  def lemma_count_lines(words, directory)
    Enumerator.new do |lines|
      lemmas(directory).sort.each do |lemma|
        lines << [lemma, words.find(lemma)&.frequency].join(FIELD)
      end
    end
  end

  # The line each sense is compared by for its relations: its id, and every relation it holds,
  # each named as the reader names that pointer and answered by the sense it points at.
  #
  # A pointer that holds between one word of a sense and one word of another is recorded by the two
  # senses it joins, never by the words: the two readers attribute such a pointer to a word
  # differently, and a word only one of them can name would read as a disagreement about the
  # dictionary. Two pointers of one name from different words of a sense to the same sense are
  # therefore one entry, so a word that carries no pointer can pass unremarked. A type the reader
  # answers only between two senses, and not on a lemma, is left out where the files write it against
  # a word of each, since the reader answers it nowhere that can be read: each edition writes two
  # verb_group pointers that way, each joining the word "bear" of one sense to "bear" of another.
  # The lines are in the order of the senses' ids, so both sides hold the same sense in the same
  # place, and one sense missing from either is a count that differs.
  #
  # @param [Words::Wordnet] words The dictionary, opened.
  # @param [String] directory The directory its data files are in.
  # @return [Enumerator<String>] One line for each sense.
  def relation_lines(words, directory)
    Enumerator.new do |lines|
      index_ids(directory).each do |id|
        synset = words.synset(id)
        next if synset.nil?

        lines << relation_line(id, synset)
      end
    end
  end

  # The line one sense is compared by for its relations, in the order of the entries: the id, then
  # each relation as its name and the sense it points at.
  def relation_line(id, synset)
    [id, synset.relations.filter_map { |relation| relation_entry(relation) }.uniq.sort.join(ENTRY)]
      .join(FIELD)
  end

  # One relation as the line holds it, or nil for a pointer the reader cannot answer: a type it has
  # no name for, and one it shows only where the files write the pointer between two senses.
  def relation_entry(relation)
    name = RELATION_NAMES[relation.relation_type]
    return nil if name.nil?
    return nil if !relation.is_semantic? && !LEMMA_NAMES.include?(name)

    "#{name}:::#{index_id(relation.destination.synset_id)}"
  end

  # The id each sense is compared under: the letter the dictionary's index files list it with, so
  # that a satellite adjective is an adjective on both sides.
  def index_id(id)
    id.sub(/\As/, "a")
  end

  # The senses a dictionary holds, by the letter its index files list them under.
  #
  # @param [String] directory The directory its data files are in.
  # @return [Array<String>] The ids.
  def index_ids(directory)
    synset_ids(directory).map { |id| index_id(id) }.uniq.sort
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

  # The line each form is compared by: the form the exception lists name, the base form each part
  # of speech went to, and the senses a lookup of the form answers.
  #
  # Every form the four exception lists name is recorded, and a form the index files also name is
  # recorded here as well: the lemma block asks after the index's words, and a form the index does
  # not name is asked after nowhere else. The base of a part of speech is the one that part of
  # speech was read under, which is what the lookup answers with, rather than every base the list
  # gives: a list that names two bases for a form ("better good well") hands the senses of both to
  # the one answer, so a base no sense hangs from is a reading of the list rather than an answer.
  # Each base is named by the letter the index files write its part of speech with, since that is
  # the letter both sides reach the senses by, and both are sorted so that the order a list happens
  # to write its bases in is not compared.
  #
  # @param [Words::Wordnet] words The dictionary, opened.
  # @param [String] directory The directory its data files are in.
  # @return [Enumerator<String>] One line for each form.
  def form_lines(words, directory)
    Enumerator.new do |lines|
      forms(directory).each do |form|
        lines << form_line(words, form)
      end
    end
  end

  # The line one form is compared by: the form, the base each part of speech went to, and the
  # senses a lookup of it answers. A form whose base the dictionary no longer holds answers with no
  # base and no sense, which is an answer and is recorded as one.
  #
  # The senses are recorded as the lemma block records them, a set in the order of their ids, since
  # an index that lists one sense of a word twice names one sense: Open English WordNet 2025's
  # `index.noun` lists the same offset twice for "am" and its `index.adv` twice for the adverb, and
  # a line that kept the repeat would compare the index file's comma rather than the answer.
  def form_line(words, form)
    homographs = words.find(form)

    [form, bases_of(homographs).join(ENTRY), homographs ? sense_ids_of(homographs) : ""].join(FIELD)
  end

  # The base form a lookup answered with in each part of speech, as [[pos, base], ...] in the order
  # of the letters, which is the order the line holds them in.
  def bases_of(homographs)
    return [] if homographs.nil?

    homographs.lemmas.sort.map { |pos, base| "#{pos}:#{base}" }
  end

  # Every form a dictionary's exception lists name, once each, in the spelling the lists write it.
  #
  # @param [String] directory The directory holding the dictionary's data files.
  # @return [Array<String>] The forms.
  def forms(directory)
    Words::Morphology.open(directory).exceptions.values.flat_map(&:keys).uniq.sort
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
  # different number of them, or the two numbers of blocks when a recording holds one fewer.
  #
  # @param [Hash] recorded The digest as the recorder wrote it: its count, its block size and its
  #   digests.
  # @param [Array<String>] lines The lines this gem answers, in their canonical order.
  # @param [String] label What one line is, for the report: "sense" or "lemma".
  # @return [Array<String>] The disagreements, empty when there are none.
  def differences(recorded, lines, label: "sense")
    size = recorded.fetch("block")
    found = digests(lines, size)
    mismatch = mismatch_of(recorded, lines, found, label)
    return [mismatch] if mismatch

    recorded.fetch("digests").each_with_index.filter_map do |digest, index|
      next if found[index] == digest

      disagreement(label: label, index: index, of: found.length, block: lines[index * size, size])
    end
  end

  # The one line that says a recording holds a different number of answers, or of blocks, from what
  # this gem answered, or nil when the two agree on both.
  def mismatch_of(recorded, lines, found, label)
    return "#{recorded['count']} #{plural(label)} were recorded and #{lines.length} were answered" \
      unless recorded["count"] == lines.length
    return nil if recorded.fetch("digests").length == found.length

    "#{recorded['digests'].length} blocks were recorded and #{found.length} were answered"
  end

  # One block of answers that differ, as the line that names it: how many blocks there are, which
  # one it is, and the first and last sense or lemma in it.
  def disagreement(label:, index:, of:, block:)
    "#{plural(label)} #{index + 1} of #{of} differ: #{block.length} of them, " \
      "#{names_of(block).first} to #{names_of(block).last}"
  end

  # What one line of a block is called, in the plural, since a report names how many of them differ:
  # "sense" is "senses" and "frequency" is "frequencies".
  def plural(label)
    label.end_with?("y") ? "#{label[0..-2]}ies" : "#{label}s"
  end

  # The id or the lemma each line of a block is of.
  def names_of(block)
    block.map { |line| line.split(FIELD).first }
  end
end
