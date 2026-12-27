# frozen_string_literal: true

module Words

  # Provides a pure ruby connector to the Wordnet dataset.
  class PureWordnetConnection

    # The streams a walk of the whole lexicon reads: the entries of a data file, and the lemmas of
    # an index file.
    include LexiconStream

    # The place in the index a synset's NLTK name is numbered by.
    include IndexPlaces

    # A syllable of a synset id: a part of speech letter and the eight digits of its offset.
    SYNSET_ID = /\A[nvras]\d{8}\z/

    # Convert single letter POS to it's multi-letter equivilent. A satellite adjective shares the
    # adjective data file with the rest.
    SHORT_TO_POS_FILE_TYPE = { "a" => "adj", "s" => "adj", "r" => "adv", "n" => "noun", "v" => "verb" }.freeze

    # The letter a part of speech answers in the index files and in a synset id.
    POS_LETTER = { "noun" => "n", "verb" => "v", "adj" => "a", "adv" => "r" }.freeze

    # An entry line of a data file: the byte offset a synset begins at, in eight digits, and a space.
    # The notice at the head of the file is indented and begins with a short number instead, and a
    # data file laid out at its offsets begins some entries with the spaces that fill the gap before
    # them, which are passed over as leading space.
    ENTRY_LINE = /\A *(\d{8}) /

    # How many lookups a connection remembers. A program that walks a text asks for the same words
    # again and again, and the memory answers them without the read of an index file; the count keeps
    # a program that walks a whole dictionary from holding every word it met.
    LOOKUP_CACHE_SIZE = 1000

    ## Returns the current connection status of the wordnet object.
    #
    # @return [true, false] The current connection status of the wordnet object.
    attr_reader :connected

    ## Returns the current connection status of the wordnet object.
    #
    # @return [true, false] The current connection status of the wordnet object.
    alias :connected? connected

    # Returns the type of the current wordnet connection.
    #
    # @return [Symbol] The current wordnet connection type, which is always :pure here: a program
    #   that opened the dictionary as :tokyo reads through this connection.
    attr_reader :connection_type

    # The directory a built dataset is looked for in, which the pure connector does not use.
    #
    # @return [Pathname, nil] The path to the data directory currently in use. Returns nil if unknown.
    attr_reader :data_path

    # The directory the dictionary is read from.
    #
    # @return [Pathname, nil] The path to the wordnet collection currently in use. Returns nil if unknown.
    attr_reader :wordnet_path

    # Returns the edition of the dictionary this connection read, as the index reports it.
    #
    # @return [Symbol, nil] The edition of the open dictionary, e.g. :princeton_30 or :oewn_2025.
    attr_reader :edition

    # Constructs a new pure ruby connector for use with the words wordnet class.
    #
    # @param [Pathname] data_path The directory a built dataset is looked for in, which no sense
    #   of this version carries.
    # @param [Pathname] wordnet_path Specifies the directory within which the wordnet dictionary can be found.
    # @return [PureWordnetConnection] A new wordnet connection.
    # @raise [BadWordnetConnector] If an invalid connector type is provided.
    def initialize(data_path, wordnet_path)

      @data_path = data_path
      @wordnet_path = wordnet_path
      @connection_type = :pure
      @connected = false

      open!

    end

    # Causes the connection specified within the wordnet object to be reopened if currently closed.
    #
    # @raise [BadWordnetConnector] If an invalid connector type is provided.
    def open!

      raise BadWordnetDataset, no_dictionary_message if @wordnet_path.nil?

      # Read the lookup index from the dictionary itself: the positions of its index entries are
      # not the same from one edition to the next, so they cannot be carried in this code.
      @dictionary = DictionaryIndex.open(@wordnet_path.to_s)
      @morphology = Morphology.open(@wordnet_path.to_s)
      @senses = SenseIndex.open(@wordnet_path.to_s)
      @edition = @dictionary.edition
      @connected = true
      nil

    end

    # Causes the current connection to wordnet to be closed.
    #
    def close!

      @connected = false
      @dictionary = nil
      @morphology = nil
      @senses = nil
      @edition = nil
      @lookups = nil
      nil

    end

    # Locates from a term any relevent homographs and constructs a homographs hash. A term the
    # dictionary does not hold is looked for again as an inflected form, in every part of speech
    # the form can be read in: "mice" finds "mouse", and "dogs" finds the noun and the verb both.
    #
    # A term already looked up is answered from what the connection remembers of it, in any case and
    # with spaces or underscores, so the second lookup of a word costs a hash read rather than the
    # read of an index file. A word the dictionary does not hold is remembered as well, since a text
    # names its names over and over.
    #
    # @param [String] term The specific term that is desired from within wordnet.
    # @return [Hash, nil] The lemma, its lemmas by part of speech, its tag sense counts and its
    #   synset ids, or nil when the dictionary holds no such word.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def homographs(term)

      unless connected?
        raise NoWordnetConnection,
              Words::NOT_CONNECTED
      end

      term = DictionaryIndex.normalise(term)
      cache = (@lookups ||= {})
      return cache[term] if cache.key?(term)

      found = homographs_of(term)
      cache.clear if cache.size >= LOOKUP_CACHE_SIZE
      cache[term] = found

    end

    # Locates from a synset_id a specific synset and constructs a synset hash.
    #
    # @param [String] synset_id The synset id to locate.
    # @return [Hash, nil] The synset's id, lexicographer's file, part of speech, words, relations
    #   and gloss, or nil when the dictionary holds no such synset.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def synset(synset_id)

      unless connected?
        raise NoWordnetConnection,
              Words::NOT_CONNECTED
      end

      synset_id = synset_id.to_s
      return nil unless synset_id.match?(SYNSET_ID)

      line = line_holding(synset_id)

      synset_hash(synset_id, line) unless line.nil?

    end

    # The synset a sense key names, which is the synset of the line of `index.sense` written with
    # that key. A key survives from one edition to the next, where a synset id names a byte offset
    # in one edition's data file.
    #
    # @param [String] sense_key The sense key, such as "mouse%1:05:00::", in any case.
    # @return [Hash, nil] The synset's id, lexicographer's file, part of speech, words, relations
    #   and gloss, or nil when the dictionary's sense index holds no line for the key.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    # @raise [BadWordnetDataset] If the dictionary ships no sense index.
    def sense(sense_key)

      unless connected?
        raise NoWordnetConnection,
              Words::NOT_CONNECTED
      end

      synset_id = @senses.sense_of(sense_key)
      synset(synset_id) unless synset_id.nil?

    end

    # The sentence frames a synset's line names, as the number of each frame and the place of the
    # lemma it belongs to. A verb's line ends with them, after its pointers: the count of frames,
    # then for each one a "+", the frame's number in base ten, and the place of the lemma in
    # hexadecimal, which is 00 where the frame belongs to every lemma of the sense.
    #
    # @param [String] synset_id The synset id to read the frames of.
    # @return [Array<Array(Integer, Integer)>, nil] A pair for each frame, in the order the line
    #   writes them, or nil when the dictionary holds no such synset. A sense that is not a verb
    #   takes no frames and answers an empty array.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def frames(synset_id)

      raise NoWordnetConnection, Words::NOT_CONNECTED unless connected?
      Frames.of(line_holding(synset_id.to_s)) if synset_id.to_s.match?(SYNSET_ID)

    end

    # Whether the dictionary this connection reads ships a sense index. A dictionary without one
    # names its senses nowhere, and answers no sense key and no frequency.
    #
    # @return [true, false] Whether it ships one.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def ships_sense_index?

      raise NoWordnetConnection, Words::NOT_CONNECTED unless connected?

      @senses.present?

    end

    # How often a synset's senses were tagged in the semantic concordance: the counts of every lemma
    # it holds, added up.
    #
    # @param [String] synset_id The id of the synset.
    # @return [Integer, nil] The count, or nil when no sense of it was ever tagged, which is also
    #   what a dictionary that ships no sense index answers.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def frequency(synset_id)

      unless connected?
        raise NoWordnetConnection,
              Words::NOT_CONNECTED
      end

      @senses.count_of(synset_id)

    end

    # How often one lemma of a synset was tagged in the semantic concordance, which is the count a
    # word's frequency in the corpus is made of.
    #
    # @param [String] synset_id The id of the synset.
    # @param [String] lemma The lemma inside it, in any case and with spaces or underscores.
    # @return [Integer, nil] The count, or nil when the dictionary ships no sense index, names no
    #   such sense, or never tagged it.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def lemma_frequency(synset_id, lemma)

      unless connected?
        raise NoWordnetConnection,
              Words::NOT_CONNECTED
      end

      @senses.count_of_lemma(synset_id, lemma)

    end

    # Provides a textual description of the current connection state of the Wordnet object.
    #
    # @return [String] A description of the connection's state, naming the directory it reads:
    #   "Words running in pure mode using wordnet files found at /opt/wordnet".
    def to_s

      "Words running in pure mode using wordnet files found at #{wordnet_path}"

    end

    private

    # The complaint made when no dictionary was found: what to do about it, and where a search
    # looked.
    #
    # @return [String] The message.
    def no_dictionary_message

      "Failed to locate a WordNet dictionary. `words data install` fetches one into your own data " \
        "directory, a dictionary installed on the system is found in #{DEFAULT_WORDNET_LOCATIONS.join(', ')}, " \
        "and one somewhere else is named as the second argument to Words::Wordnet.new."
    end

    # The homographs of a term: the dictionary's entries for the term itself, in every part of
    # speech it holds it in, and the entries of every base form it inflects, each read in the part
    # of speech it was detached for. A form is read in every part of speech it can be, because an
    # inflection belongs to each of them: "dogs" is both a plural noun and a third person verb.
    #
    # @param [String] term The term to read.
    # @return [Hash, nil] The homographs, or nil if the dictionary holds neither the term nor a
    #   base form of it.
    def homographs_of(term)

      term = DictionaryIndex.normalise(term)
      readings = DictionaryIndex::POS.each_with_object({}) do |pos, found|
        ([term] + @morphology.base_forms(term, pos)).each do |word|
          homographs = @dictionary.homographs(word, pos: pos)
          (found[POS_LETTER[pos]] ||= []) << [word, homographs] unless homographs.nil?
        end
      end
      return nil if readings.empty?

      homographs_hash(term, readings)

    end

    # The line the dictionary writes a synset on, or nil where no line holds it.
    #
    # A synset's line begins at the offset its id names and starts with that offset, eight digits
    # wide. Seeking anywhere else reads another synset, or the middle of a line, or the licence a
    # data file begins with, and none of those is the synset asked for. An id whose letter is the
    # satellites' has to reach a satellite too: the letter an adjective is listed under names the
    # head of a cluster, so an "s" id that reaches an "a" line names no sense, rather than naming
    # the adjective the satellite hangs from.
    #
    # @param [String] synset_id The id of the synset wanted.
    # @return [String, nil] The line, or nil where the dictionary writes no such synset.
    def line_holding(synset_id)

      offset = synset_id[1..].to_i
      line = line_at(SHORT_TO_POS_FILE_TYPE[synset_id[0, 1]], offset)

      return nil if line.nil? || !line.start_with?("#{format('%08d', offset)} ")
      return nil if synset_id.start_with?("s") && line.split(" ", 4)[2] != "s"

      line

    end

    # The homographs hash the connectors hand to Words::Homographs, from what each part of speech
    # answered. The senses are listed part of speech by part of speech, as the index files hold
    # them, and the lemma is the term itself where the dictionary holds it, otherwise the first
    # base form Words::Morphology prefers.
    #
    # @param [String] term The term that was read.
    # @param [Hash] readings The entries found, by the letter of their part of speech.
    # @return [Hash] The homographs hash.
    def homographs_hash(term, readings)

      { "lemma" => primary_lemma(term, readings),
        "lemmas" => readings.transform_values { |entries| entries.first[0] },
        "tagsense_counts" => readings_of(readings, "tagsense_counts"),
        "synset_ids" => readings_of(readings, "synset_ids") }

    end

    # The base form a lookup answers with: the term itself where the dictionary holds it, and
    # otherwise the first base form the morphology prefers that the dictionary holds in the part of
    # speech the morphology found it for.
    #
    # @param [String] term The term that was read.
    # @param [Hash] readings The entries found, by the letter of their part of speech.
    # @return [String] The base form.
    def primary_lemma(term, readings)

      answered = [[term, nil]] + @morphology.base_forms_with_pos(term)
      found = answered.find do |word, pos|
        entries = pos.nil? ? readings.values.flatten(1) : readings.fetch(POS_LETTER[pos], [])
        entries.any? { |read| read[0] == word }
      end
      found[0]

    end

    # The line of a data file at an offset, or nil when the offset lies past its end.
    #
    # The line is read as UTF-8 whatever locale the process runs in. The files are not plain ASCII:
    # Open English WordNet writes accented lemmas and glosses, and a gloss quoting 72° turns into
    # something else or raises a compatibility error when the bytes are decoded in the locale's
    # encoding instead.
    #
    # @param [String] pos_file The data file to read, as its part of speech names it.
    # @param [Integer] offset Where in that file the line begins.
    # @return [String, nil] The line, without its newline.
    def line_at(pos_file, offset)

      File.open(@wordnet_path + "data.#{pos_file}", "rb:UTF-8") do |file|
        file.seek(offset)
        file.gets&.chomp
      end

    end

    # The synset hash Words::Synset reads, from the line of the data file that holds the synset.
    #
    # A line reads <offset> <lexical file> <synset type> <word count> <word> <lexical id> ...
    # <pointer count> <pointers...> | <gloss>, as Princeton's file format manual describes it.
    #
    # @param [String] synset_id The id of the synset the line holds.
    # @param [String] line The line of the data file.
    # @return [Hash] The synset hash.
    def synset_hash(synset_id, line)

      data_line, gloss = line.strip.split(" | ")
      lexical_filenum, synset_type, word_count, *data_parts = data_line.split(" ")[1..]
      words = words_of(word_count, data_parts)
      relations = Array.new(data_parts.shift.to_i).map { relation_of(data_parts) }

      { "synset_id" => synset_id, "lexical_filenum" => lexical_filenum, "synset_type" => synset_type,
        "words" => words, "relations" => relations.join("|"), "gloss" => gloss.to_s.strip }

    end

    # The words of a synset's line, each as the lemma and the lexical id that follows it: the count
    # is the number of them, written in hexadecimal.
    def words_of(count, data_parts)

      Array.new(count.to_i(16)).map { "#{data_parts.shift}.#{data_parts.shift}" }.join("|")

    end

    # One pointer of a synset's line, as the symbol and the three numbers that follow it: its
    # target, the part of speech, and the word of each sense it holds between.
    def relation_of(data_parts)

      "#{data_parts.shift}.#{data_parts.shift}.#{data_parts.shift}.#{data_parts.shift}"

    end

    # Every value a field of the entries found holds, joined as the file joins them: the answer one
    # entry gives is kept as the file writes it, and a value an earlier entry has already given is
    # passed over, since that is the same sense reached a second time.
    #
    # The two cases are not the same thing. An index line may name one synset twice, which is the
    # dictionary saying the term has two senses there and is what the reference reader answers; a
    # term read under more than one entry, through a base form or another part of speech, reaches
    # one sense twice, which is one sense.
    def readings_of(readings, field)

      entries = readings.values.flatten(1).map { |_, homographs| homographs[field].split("|") }
      entries.each_with_object([]) do |values, kept|
        kept.concat(values.reject { |value| kept.include?(value) })
      end.join("|")

    end

  end

end
