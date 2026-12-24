# frozen_string_literal: true

module Words

  # The walk of a whole lexicon, as the dictionary class offers it: every synset of a part of
  # speech, and every lemma, without knowing the words first.
  module LexiconWalk

    # The parts of speech a walk names, by the symbol a caller asks for, and the data file each is
    # read from.
    WALK_POS = { noun: "noun", verb: "verb", adjective: "adj", adverb: "adv" }.freeze

    # The order the parts of speech are walked in when a caller names none.
    WALK_ORDER = %i[noun verb adjective adverb].freeze

    # Goes through the dictionary without knowing the words first: every synset of a part of
    # speech, or of every part of speech when none is named, in the order its data file writes
    # them, each built from the line just read and yielded before the next line is read.
    #
    # @param [Symbol, nil] pos The part of speech to walk, one of :noun, :verb, :adjective or
    #   :adverb, or nil to walk the four in turn. A satellite adjective is included with the
    #   adjectives, as NLTK's all_synsets("a") includes one.
    # @return [Enumerator] The synsets, when no block is given.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    # @raise [ArgumentError] If pos is not one of the four parts of speech.
    def each_synset(pos = nil)

      raise NoWordnetConnection, NOT_CONNECTED unless connected?
      parts = walk_parts(pos)
      return enum_for(:each_synset, pos) unless block_given?

      parts.each do |part|
        @wordnet_connection.each_synset(WALK_POS[part]) do |synset_id, synset_hash|
          yield Synset.new(synset_id, @wordnet_connection, nil, synset_hash)
        end
      end

      nil
    end

    # Goes through the dictionary's index without knowing the words first: every lemma of a part
    # of speech, in the order its index file writes them and with the underscores of a compound
    # written as spaces.
    #
    # @param [Symbol, nil] pos The part of speech to walk, one of :noun, :verb, :adjective or
    #   :adverb, or nil to walk the four in turn.
    # @return [Enumerator] The lemmas, when no block is given.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    # @raise [ArgumentError] If pos is not one of the four parts of speech.
    def each_lemma(pos = nil, &block)

      raise NoWordnetConnection, NOT_CONNECTED unless connected?
      parts = walk_parts(pos)
      return enum_for(:each_lemma, pos) unless block_given?

      # A walk of one part of speech answers each line of its index; a walk of all four answers a
      # lemma once, the first time it appears in the order the parts of speech are read.
      seen = pos.nil? ? {} : nil
      parts.each { |part| walk_lemmas(WALK_POS[part], seen, &block) }

      nil
    end

    private

    # The lemmas of one index file, each yielded unless it was yielded before. A walk of a single
    # part of speech passes no record of what it has yielded, and answers each line of the file;
    # a walk of all four passes one, and answers a lemma the first time it appears.
    #
    # @param [String] pos_file The index file to read, as its part of speech names it.
    # @param [Hash, nil] seen The lemmas yielded already, or nil to yield every line.
    # @yieldparam [String] lemma The lemma the line holds.
    def walk_lemmas(pos_file, seen, &block)

      @wordnet_connection.each_lemma(pos_file) do |lemma|
        next if seen&.key?(lemma)

        seen[lemma] = true if seen
        yield lemma
      end
    end

    # The parts of speech a walk reads, in the order it reads them.
    #
    # @param [Symbol, nil] pos The part of speech named, or nil for all four.
    # @return [Array<Symbol>] The parts of speech.
    # @raise [ArgumentError] If pos is not one of the four parts of speech.
    def walk_parts(pos)

      return WALK_ORDER if pos.nil?
      return [pos] if WALK_POS.key?(pos)

      raise ArgumentError, "no part of speech #{pos.inspect}: each synset and each lemma walk " \
                           ":noun, :verb, :adjective and :adverb"
    end

  end

  # The streams a walk of the whole lexicon reads, as a connector offers them: the entries of a
  # data file and the lemmas of an index file, one line at a time.
  #
  # The tables the stream reads through are the connector's own, named on the class rather than
  # looked up here, since a module reads its own constants and not the ones of the class it is
  # included in.
  module LexiconStream

    # Every synset of one part of speech, read a line at a time from the data file that holds it,
    # in the order the file writes them.
    #
    # The file is streamed: a line is read, a synset hash is built from it, and both are yielded
    # before the next line is read, so a walk of a whole dictionary holds one synset at a time
    # rather than all of them. The id answers as a lookup answers it, with the letter the index
    # files name the part of speech with: a satellite adjective is "a", as its head is.
    #
    # @param [String] pos_file The data file to read, as its part of speech names it: "noun",
    #   "verb", "adj" or "adv".
    # @yieldparam [String] synset_id The id of the synset the line holds.
    # @yieldparam [Hash] synset_hash The synset as the line reads it.
    # @return [Enumerator] The entries, when no block is given.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def each_synset(pos_file)

      ensure_connected!
      return enum_for(:each_synset, pos_file) unless block_given?

      path = File.join(@wordnet_path.to_s, "data.#{pos_file}")
      return unless File.exist?(path)

      each_entry(path, self.class::POS_LETTER.fetch(pos_file)) do |synset_id, line|
        yield synset_id, synset_hash(synset_id, line)
      end
    end

    # Every lemma of one part of speech's index file, in the order the file writes them, with the
    # underscores the index writes a space between words as spaces.
    #
    # The file is streamed, as the data files are: a lemma is yielded before the line after it is
    # read.
    #
    # @param [String] pos_file The index file to read, as its part of speech names it.
    # @yieldparam [String] lemma The lemma the line holds.
    # @return [Enumerator] The lemmas, when no block is given.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def each_lemma(pos_file, &block)

      ensure_connected!
      return enum_for(:each_lemma, pos_file) unless block_given?

      path = File.join(@wordnet_path.to_s, "index.#{pos_file}")
      return unless File.exist?(path)

      each_index_line(path, &block)
    end

    private

    # Refuses a read of a dictionary that is closed, naming the call that opens one.
    #
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def ensure_connected!

      return if connected?

      raise NoWordnetConnection,
            Words::NOT_CONNECTED
    end

    # The entry lines of a data file, each as the id its offset names, and the line itself.
    #
    # @param [String] path The data file.
    # @param [String] letter The letter the part of speech answers in an id.
    # @yieldparam [String] synset_id The id of the synset the line holds.
    # @yieldparam [String] line The line, without its newline.
    def each_entry(path, letter)

      File.open(path, "rb:UTF-8") do |file|
        file.each_line do |line|
          offset = entry_offset(line)
          next if offset.nil?

          yield "#{letter}#{offset}", line.strip
        end
      end
    end

    # The lemma lines of an index file, each as its lemma with the underscores read as spaces.
    #
    # @param [String] path The index file.
    # @yieldparam [String] lemma The lemma the line holds.
    def each_index_line(path)

      File.open(path, "rb:UTF-8") do |file|
        file.each_line do |line|
          next if line.getbyte(0) <= 32 # the notice is indented, and a blank line is no entry

          yield line[/\A\S+/].tr("_", " ")
        end
      end
    end

    # The offset a data file's entry line begins with, or nil for a line that is no entry: the
    # notice at the head of the file, or the space that fills the gap before an entry.
    #
    # @param [String] line One line of a data file.
    # @return [String, nil] The eight digits of the offset, or nil when the line holds no entry.
    def entry_offset(line)

      match = self.class::ENTRY_LINE.match(line)
      match && match[1]

    end

  end

end
