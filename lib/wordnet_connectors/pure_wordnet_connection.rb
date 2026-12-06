# coding: utf-8

module Words

    # Provides a pure ruby connector to the Wordnet dataset.
  class PureWordnetConnection

    # A syllable of a synset id: a part of speech letter and the eight digits of its offset.
    SYNSET_ID = /\A[nvras]\d{8}\z/

  # Convert single letter POS to it's multi-letter equivilent. A satellite adjective shares the
  # adjective data file with the rest.
    SHORT_TO_POS_FILE_TYPE = { 'a' => 'adj', 's' => 'adj', 'r' => 'adv', 'n' => 'noun', 'v' => 'verb' }

  # The letter a part of speech answers in the index files and in a synset id.
    POS_LETTER = { 'noun' => 'n', 'verb' => 'v', 'adj' => 'a', 'adv' => 'r' }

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
  # @return [Symbol] The current wordnet connection type. Currently supported :pure & :tokyo.
    attr_reader :connection_type

  # Returns the datapath currently in use (this may be irrelevent when using the pure connector and thus could be nil.)
  #
  # @return [Pathname, nil] The path to the data directory currently in use. Returns nil if unknown.
    attr_reader :data_path

  # Returns the path to the wordnet collection currently in use (this may be irrelevent when using the tokyo connector and thus could be nil.)
  #
  # @return [Pathname, nil] The path to the wordnet collection currently in use. Returns nil if unknown.
    attr_reader :wordnet_path

  # Returns the edition of the dictionary this connection read, as the index reports it.
  #
  # @return [Symbol, nil] The edition of the open dictionary, e.g. :princeton_30 or :oewn.
    attr_reader :edition

  # Constructs a new pure ruby connector for use with the words wordnet class.
  #
  # @param [Pathname] data_path Specifies the directory within which constructed datasets can be found (evocations etc...)
  # @param [Pathname] wordnet_path Specifies the directory within which the wordnet dictionary can be found.
  # @return [PureWordnetConnection] A new wordnet connection.
  # @raise [BadWordnetConnector] If an invalid connector type is provided.
    def initialize(data_path, wordnet_path)

      @data_path, @wordnet_path, @connection_type, @connected = data_path, wordnet_path, :pure, false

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
        return nil

    end

  # Causes the current connection to wordnet to be closed.
  #
    def close!

      @connected, @dictionary, @morphology, @senses, @edition, @lookups = false, nil, nil, nil, nil, nil
        return nil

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
  # @result [Hash, nil] A hash in the format { 'lemma' => ..., 'lemmas' => ..., 'tagsense_counts' => ..., 'synset_ids' => ...  }, or nil if no homographs are available.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def homographs(term)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        term = term.to_s.gsub(" ", "_").downcase
        cache = (@lookups ||= {})
        return cache[term] if cache.key?(term)

        found = homographs_of(term)
        cache.clear if cache.size >= LOOKUP_CACHE_SIZE
        cache[term] = found

    end

  # Locates from a synset_id a specific synset and constructs a synset hash.
  #
  # @param [String] synset_id The synset id to locate.
  # @result [Hash, nil] A hash in the format { "synset_id" => ..., "lexical_filenum" => ..., "synset_type" => ..., "words" => ..., "relations" => ..., "gloss" => ... }, or nil if no synset is available.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def synset(synset_id)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        synset_id = synset_id.to_s
        return nil unless synset_id.match?(SYNSET_ID)

        offset = synset_id[1..-1].to_i
        line = line_at(SHORT_TO_POS_FILE_TYPE[synset_id[0, 1]], offset)

        # A synset's line begins at the offset its id names and starts with that offset, eight
        # digits wide. Seeking anywhere else reads another synset, or the middle of a line, or the
        # licence a data file begins with, and none of those is the synset asked for.
        return nil if line.nil? || !line.start_with?("#{format('%08d', offset)} ")

        synset_hash(synset_id, line)

    end

  # Locates the sense key of each lemma of a synset.
  #
  # @param [String] synset_id The id of the synset.
  # @param [Array<String>] words The lemmas of the synset, as the data file writes them.
  # @result [Array<String, nil>] The key of each lemma, in order, or nil where the dictionary ships
  #   no sense index or names no sense for a lemma.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def sense_keys(synset_id, words)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        @senses.keys_for(synset_id, words)

    end

  # How often a synset's senses were tagged in the semantic concordance: the counts of every lemma
  # it holds, added up.
  #
  # @param [String] synset_id The id of the synset.
  # @result [Integer] The count, zero when the dictionary ships no sense index.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def frequency(synset_id)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        @senses.count_of(synset_id)

    end

  # How often one lemma of a synset was tagged in the semantic concordance, which is the count a
  # word's frequency in the corpus is made of.
  #
  # @param [String] synset_id The id of the synset.
  # @param [String] lemma The lemma inside it, in any case and with spaces or underscores.
  # @result [Integer] The count, zero when the dictionary ships no sense index or names no
  #   such sense.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def lemma_frequency(synset_id, lemma)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        @senses.count_of_lemma(synset_id, lemma)

    end

  # Provides a textural description of the current connection state of the Wordnet object.
  #
  # @return [String] A textural description of the current connection state of the Wordnet object. e.g. "Words not Connected" or "Words running in pure mode using wordnet files found at /opt/wordnet"
    def to_s

      "Words running in pure mode using wordnet files found at #{wordnet_path}"

    end

  private

  # The complaint made when no dictionary was found: what to do about it, and where a search
  # looked.
  #
  # @result [String] The message.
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
  # @result [Hash, nil] The homographs, or nil if the dictionary holds neither the term nor a
  #   base form of it.
    def homographs_of(term)

      term = term.to_s.gsub(" ", "_").downcase
      readings = DictionaryIndex::POS.each_with_object({}) do |pos, found|
        ([term] + @morphology.base_forms(term, pos)).each do |word|
          homographs = @dictionary.homographs(word, pos: pos)
          (found[POS_LETTER[pos]] ||= []) << [word, homographs] unless homographs.nil?
        end
      end
      return nil if readings.empty?

        homographs_hash(term, readings)

    end

  # The homographs hash the connectors hand to Words::Homographs, from what each part of speech
  # answered. The senses are listed part of speech by part of speech, as the index files hold
  # them, and the lemma is the term itself where the dictionary holds it, otherwise the first
  # base form Words::Morphology prefers.
  #
  # @param [String] term The term that was read.
  # @param [Hash] readings The entries found, by the letter of their part of speech.
  # @result [Hash] The homographs hash.
    def homographs_hash(term, readings)

      lemmas = readings.transform_values { |entries| entries.first[0] }
      counts = readings.values.flat_map { |entries| entries.flat_map { |_, homographs| homographs["tagsense_counts"].split("|") } }

      { "lemma" => primary_lemma(term, readings),
        "lemmas" => lemmas,
        "tagsense_counts" => counts.uniq.join("|"),
        "synset_ids" => readings.values.flat_map { |entries| entries.flat_map { |_, homographs| homographs["synset_ids"].split("|") } }.uniq.join("|") }

    end

  # The base form a lookup answers with: the term itself where the dictionary holds it, and
  # otherwise the first base form the morphology prefers that the dictionary holds in the part of
  # speech the morphology found it for.
  #
  # @param [String] term The term that was read.
  # @param [Hash] readings The entries found, by the letter of their part of speech.
  # @result [String] The base form.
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
  # @param [String] pos_file The data file to read, as its part of speech names it.
  # @param [Integer] offset Where in that file the line begins.
  # @return [String, nil] The line, without its newline.
    def line_at(pos_file, offset)

      File.open(@wordnet_path + "data.#{pos_file}", "r") do |file|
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
      lexical_filenum, synset_type, word_count, *data_parts = data_line.split(" ")[1..-1]
      words = Array.new(word_count.to_i(16)).map { "#{data_parts.shift}.#{data_parts.shift}" }
      relations = Array.new(data_parts.shift.to_i).map { "#{data_parts.shift}.#{data_parts.shift}.#{data_parts.shift}.#{data_parts.shift}" }
      { "synset_id" => synset_id, "lexical_filenum" => lexical_filenum, "synset_type" => synset_type, "words" => words.join('|'), "relations" => relations.join('|'), "gloss" => gloss.to_s.strip }

    end

  end

end
