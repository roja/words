# frozen_string_literal: true

module Words

  # Reads a dictionary's sense index, the file that gives each sense its sense key.
  #
  # WordNet names a sense by a key rather than by a number: `mouse%1:05:00::` is the first sense
  # of the noun `mouse`. The file `index.sense` holds one line per sense, four fields wide: the
  # sense key, the offset of the synset the sense is in, the sense's number among the senses of
  # its lemma, and the number of times the sense was tagged in the semantic concordance, which is
  # the count a word's frequency is made of.
  #
  # A dictionary that ships no such file answers nothing here: the sense of a synset is then
  # unknown rather than absent, and a frequency is nil, which is what a sense the concordance never
  # tagged answers as well. A count of zero is no count: the files write one where they record none.
  class SenseIndex

    # The first digit of a sense key names the part of speech, which the file writes as a number.
    SENSE_TYPE_TO_POS = { "1" => "n", "2" => "v", "3" => "a", "4" => "r", "5" => "s" }.freeze

    # The letter each part of speech answers in a synset id, in the order a lookup reports them.
    POS_LETTERS = %w[n v a r].freeze

    # The letter a sense of that part of speech is kept under. A satellite adjective hangs from a
    # head adjective in the same data file, and its keys are read with the adjectives'.
    LETTER_OF = { "n" => "n", "v" => "v", "a" => "a", "s" => "a", "r" => "r" }.freeze

    # The sense indexes already read, by the file they were read from, and the lock that guards
    # them: a program that opens one dictionary per request or per job reads its index once.
    @open = {}
    @open_lock = Mutex.new

    class << self

      # How many dictionaries' sense indexes are held at once. An index is read-only once it is
      # built, so the same one is handed to every reader of the same dictionary, and the count
      # keeps a program that opens many dictionaries from holding all of them.
      KEPT = 4

      # Reads the sense index of the dictionary in the directory given, or answers with the one
      # already read for that dictionary.
      #
      # @param [String, Pathname] directory The directory holding the dictionary's data files.
      # @return [SenseIndex] The sense index of that dictionary, empty when it ships none.
      def open(directory)
        key = key_for(directory)
        held = @open_lock.synchronize { @open[key] }
        return held unless held.nil?

        index = new(directory)
        @open_lock.synchronize do
          @open.shift while @open.size >= KEPT
          @open[key] ||= index
        end
      end

      # What an index is remembered by: the directory it was read from, and the sense index file as
      # it stood, so that a dictionary rewritten in place is read again rather than answered from
      # the copy of its former self.
      #
      # @param [String, Pathname] directory The directory holding the dictionary's data files.
      # @return [Array] The key.
      def key_for(directory)
        directory = File.expand_path(directory.to_s)
        path = File.join(directory, "index.sense")
        stat = begin
          File.stat(path)
        rescue SystemCallError
          nil
        end
        [directory, stat&.mtime&.to_f, stat&.size]
      end

      # The lemma a sense key names: what comes before the first `%`.
      #
      # @param [String] key A sense key.
      # @return [String] The lemma the key is of, with underscores, as the files spell one.
      def lemma_of(key)
        key.to_s.split("%").first.to_s
      end

      # The part of speech a sense key is of.
      #
      # @param [String] key A sense key.
      # @return [String, nil] The part of speech letter the key's type digit names.
      def pos_of(key)
        SENSE_TYPE_TO_POS[key.to_s.split("%").last.to_s[0]]
      end

      # The characters Open English WordNet's export writes in place of a character a sense key
      # cannot hold, so that a key's lemma can be read back as the lemma of a synset.
      ESCAPES = { "-apos-" => "'", "-sol-" => "/", "-plus-" => "+" }.freeze

      # A lemma as a sense key spells it, ready to be compared with a word of a synset: spaces
      # become underscores, the escapes a key may hold are read back, and a run of hyphens becomes
      # one, since the export writes a hyphen inside a lemma as two and its keys read "3--d" for
      # the lemma "3-D".
      #
      # @param [String] lemma The lemma or the word.
      # @return [String] The lemma in one spelling.
      def normalise_lemma(lemma)
        text = lemma.to_s.tr(" ", "_").downcase
        ESCAPES.each { |escape, character| text = text.gsub(escape, character) }
        text.gsub(/-+/, "-")
      end

      # One line of a sense index as its key, its synset, its number and its count.
      #
      # @param [String] line One line of `index.sense`.
      # @return [Hash, nil] The sense, or nil for a line that is not one.
      def parse_line(line)
        key, offset, number, count = line.split
        return nil if key.nil? || offset.nil?

        { "key" => key, "number" => number.to_i, "count" => count.to_i }
      end

    end

    # @param [String, Pathname] directory The directory holding the dictionary's data files.
    def initialize(directory)
      @directory = File.expand_path(directory.to_s)
    end

    # The senses of a synset, in the order the dictionary numbers them.
    #
    # A byte offset is what the sense index holds, and it is per data file: the same offset names
    # one synset in `data.noun` and another in `data.verb`. A synset is therefore found by the
    # part of speech its id begins with as well as by its offset, and the part of speech comes
    # from each sense key rather than from the line it shares an offset with.
    #
    # @param [String] synset_id The id of the synset.
    # @return [Array<Hash>] The senses, each with its key, its number and its count.
    def senses(synset_id)
      table.senses(letter_of(synset_id), offset_of(synset_id))
    end

    # The number of times the senses of a synset were tagged in the semantic concordance.
    #
    # @param [String] synset_id The id of the synset.
    # @return [Integer, nil] The count, or nil when no sense of it was ever tagged, which is also
    #   what a dictionary that ships no count of its own answers.
    def count_of(synset_id)
      counted(senses(synset_id))
    end

    # The number of times one lemma of a synset was tagged, which is the count a word's frequency
    # is made of. A synset carries the counts of every word it lists, and a lookup of one of them
    # takes only that one's.
    #
    # @param [String] synset_id The id of the synset.
    # @param [String] lemma The lemma inside it, in any case and with spaces or underscores.
    # @return [Integer, nil] The count, or nil when the synset holds no such sense or none of its
    #   senses was ever tagged.
    def count_of_lemma(synset_id, lemma)
      wanted = self.class.normalise_lemma(lemma)
      counted(senses(synset_id)
        .select { |sense| self.class.normalise_lemma(self.class.lemma_of(sense["key"])) == wanted })
    end

    # @return [true, false] Whether the dictionary ships a sense index.
    def present?
      File.exist?(File.join(@directory, "index.sense"))
    end

    private

    # The counts of the senses given, added up, or nil when none of them carries one.
    def counted(senses)
      counts = senses.filter_map { |sense| sense["count"] }
      counts.sum unless counts.empty?
    end

    def offset_of(synset_id)
      synset_id.to_s[1..].to_i
    end

    # The part of speech a synset id is of, as the letter its senses are kept under.
    def letter_of(synset_id)
      LETTER_OF.fetch(synset_id.to_s[0, 1]) { synset_id.to_s[0, 1] }
    end

    # The table this index reads, built from the dictionary the first time a sense is asked for and
    # kept beside the lookup index, so that a program that opens the same dictionary again reads a
    # copy of it rather than the whole of index.sense. A program that looks words up and reads their
    # glosses never asks for a sense key or a count, and so never pays for either.
    #
    # @return [SenseTable] The table.
    def table
      @table ||= SenseTable.open(@directory)
    end

  end

end
