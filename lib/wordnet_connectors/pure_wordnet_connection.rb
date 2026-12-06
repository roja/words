# coding: utf-8

module Words

    # Provides a pure ruby connector to the Wordnet dataset.
  class PureWordnetConnection

  # Convert single letter POS to it's multi-letter equivilent
    SHORT_TO_POS_FILE_TYPE = { 'a' => 'adj', 'r' => 'adv', 'n' => 'noun', 'v' => 'verb' }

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

      raise BadWordnetDataset, "Failed to locate the wordnet database. Please ensure it is installed and that if it resides at a custom path that path is given as an argument when constructing the Words object." if @wordnet_path.nil?

        # Read the lookup index from the dictionary itself: the positions of its index entries are
        # not the same from one edition to the next, so they cannot be carried in this code.
        @dictionary = DictionaryIndex.open(@wordnet_path.to_s)
        @edition = @dictionary.edition
        @connected = true

        # try and open evocations too
        evocation_path = @data_path + 'evocations.dmp'
        File.open(evocation_path, 'r') do |file|
          @evocations = Marshal.load file.read
        end if evocation_path.exist?
        return nil

    end

  # Causes the current connection to wordnet to be closed.
  #
    def close!

      @connected, @dictionary, @edition = false, nil, nil
        return nil

    end

  # Locates from a term any relevent homographs and constructs a homographs hash.
  #
  # @param [String] term The specific term that is desired from within wordnet.
  # @result [Hash, nil] A hash in the format { 'lemma' => ..., 'tagsense_counts' => ..., 'synset_ids' => ...  }, or nil if no homographs are available.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def homographs(term)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        @dictionary.homographs(term)

    end

  # Locates from a synset_id a specific synset and constructs a synset hash.
  #
  # @param [String] synset_id The synset id to locate.
  # @result [Hash, nil] A hash in the format { "synset_id" => ..., "lexical_filenum" => ..., "synset_type" => ..., "words" => ..., "relations" => ..., "gloss" => ... }, or nil if no synset is available.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def synset(synset_id)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        pos = synset_id[0, 1]
        File.open(@wordnet_path + "data.#{SHORT_TO_POS_FILE_TYPE[pos]}", "r") do |file|
          file.seek(synset_id[1..-1].to_i)
      data_line, gloss = file.readline.strip.split(" | ")
      lexical_filenum, synset_type, word_count, *data_parts = data_line.split(" ")[1..-1]
      words = Array.new(word_count.to_i(16)).map { "#{data_parts.shift}.#{data_parts.shift}" }
      relations = Array.new(data_parts.shift.to_i).map { "#{data_parts.shift}.#{data_parts.shift}.#{data_parts.shift}.#{data_parts.shift}" }
      return { "synset_id" => synset_id, "lexical_filenum" => lexical_filenum, "synset_type" => synset_type, "words" => words.join('|'), "relations" => relations.join('|'), "gloss" => gloss.strip }
        end

    end

  # Returns wheter evocations are currently avalable to use with the current wordnet object. (More information on setting these up can be found within the README)
  #
  # @return [true, false] Whether evocations are currently available or not.
    def evocations?

      !evocations('n08112402').nil?

    end

  # Locates from a synset id any relevent evocations and constructs an evocations hash.
  #
  # @see Synset
  # @param [String] senset_id The id number of a specific synset.
  # @result [Hash, nil] A hash in the format { 'relations' => ..., 'means' => ..., 'medians' => ... }, or nil if no evocations are available.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def evocations(synset_id)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?

        if defined? @evocations
          raw_evocations = @evocations[synset_id + "s"]
      { 'relations' => raw_evocations[0], 'means' => raw_evocations[1], 'medians' => raw_evocations[2]} unless raw_evocations.nil?
        else
          nil
        end

    end

  # Provides a textural description of the current connection state of the Wordnet object.
  #
  # @return [String] A textural description of the current connection state of the Wordnet object. e.g. "Words not Connected" or "Words running in pure mode using wordnet files found at /opt/wordnet"
    def to_s

      "Words running in pure mode using wordnet files found at #{wordnet_path}"

    end

  end

end
