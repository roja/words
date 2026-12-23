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
  # A key is the one question such a dictionary is refused rather than answered, since a key names a
  # line of that file and a dictionary without one names no sense at all.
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

      # A lemma as the export writes it in a key: every hyphen doubled, and the characters a key
      # cannot hold written as the escapes it uses for them.
      #
      # @param [String] lemma The lemma, in the spelling a key reads it back to.
      # @return [String] The lemma as the export writes it.
      def escaped_lemma(lemma)
        text = lemma.gsub("-", "--")
        ESCAPES.each { |escape, character| text = text.gsub(character, escape) }
        text
      end

      # The keys a sense is looked for under, in the order to try them: the key as given, and then
      # the other spelling of its lemma. Keys are read in lower case, which is how every index
      # writes one, and Open English WordNet 2025's export writes the hyphens and the escaped
      # characters of a lemma differently from the keys the gem writes for the same sense.
      #
      # @param [String] key The sense key.
      # @return [Array<String>] The keys to look for, each of them once.
      def spellings_of(key)
        key = key.to_s.downcase
        lemma = lemma_of(key)
        rest = key[lemma.length..].to_s
        canonical = normalise_lemma(lemma)
        [key, "#{canonical}#{rest}", "#{escaped_lemma(canonical)}#{rest}"].uniq
      end

      # The lemma a sense key names, as a lookup of the word spells one: the underscores a key
      # holds become spaces, the escapes are read back, and a run of hyphens is read as one.
      #
      # @param [String] key A sense key.
      # @return [String] The lemma the key names.
      def lemma_in_key(key)
        normalise_lemma(lemma_of(key)).tr("_", " ")
      end

      # The id of the synset a sense key names, from the part of speech its type digit names and
      # the offset the index gives it. A satellite adjective's type digit names the adjectives,
      # which is the letter a lookup answers it under.
      #
      # @param [String] key A sense key.
      # @param [String, Integer] offset The offset the index gives it.
      # @return [String, nil] The id, or nil for a type digit that names no part of speech.
      def synset_id_of(key, offset)
        letter = LETTER_OF[pos_of(key)]
        letter && "#{letter}#{format('%08d', offset.to_i)}"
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

    # The synset a sense key names: the offset of the line of the index that is written with the
    # key, read in the data file of the part of speech the key's type digit names.
    #
    # A key is read in lower case, and in either of the two spellings an edition writes one in, so
    # a key the gem writes for a sense is read back to that sense on every edition. A key no line
    # of the index holds answers nil, as a word the dictionary does not hold does.
    #
    # @param [String] key The sense key, such as "mouse%1:05:00::".
    # @return [String, nil] The id of the synset, or nil when the index holds no line for the key.
    # @raise [BadWordnetDataset] If the dictionary ships no sense index, which names no sense at
    #   all rather than naming no sense under this key.
    def sense_of(key)
      raise BadWordnetDataset, missing_index_message unless present?

      line = keys.line_named(self.class.spellings_of(key))
      line && self.class.synset_id_of(line[0], line[1])
    end

    # @return [true, false] Whether the dictionary ships a sense index.
    def present?
      File.exist?(index_path)
    end

    private

    # The lines of the index, found by key.
    #
    # @return [Keys] The lines.
    def keys
      @keys ||= Keys.new(@directory)
    end

    def index_path
      File.join(@directory, "index.sense")
    end

    # What a dictionary that ships no sense index is refused with: a key names a line of that file,
    # and a dictionary without one can answer no key, which is not the same as holding none.
    def missing_index_message
      "no index.sense in #{@directory}: a sense key names a line of that file, and this dictionary " \
        "ships none. Princeton WordNet and Open English WordNet ship one with every edition."
    end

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

    # The lines of a dictionary's `index.sense`, found by the key a sense is written with.
    #
    # Every edition writes the file in key order, so a line is found by a search of it: a position in
    # the middle of a line reads on to the next one, and the line asked for costs as many steps as the
    # file has doublings. An index that is not in key order, which an extract of a dictionary can be,
    # is read through once and its lines remembered, so that a key it holds is never answered with nil.
    class Keys

      # @param [String] directory The directory holding the dictionary's data files.
      def initialize(directory)

        @path = File.join(directory, "index.sense")

      end

      # The line of the index written with the first of the keys given that it holds, as the key the
      # line is written with and the offset that follows it.
      #
      # @param [Array<String>] keys The keys to look for, in the order to try them.
      # @return [Array(String, String), nil] The key and the offset, or nil for no line.
      def line_named(keys)

        keys.each do |key|
          found = line_for(key)
          return found unless found.nil?
        end
        nil

      end

      private

      # The line written with the key given, or nil for a key the index does not hold. The line is
      # read as bytes, so the key is compared as the same bytes: an index whose lemmas are UTF-8
      # holds a key in those bytes, and comparing it with a string in the text encoding would order
      # the two differently.
      def line_for(key)

        key = key.to_s.b
        search(key) || unordered && unordered[key]

      end

      # The line whose first field is the key given, by a search of the index's lines, or nil.
      def search(key)

        File.open(@path, "rb") do |file|
          at = (0...file.size).bsearch { |position| at_or_after?(file, position, key) }
          found = at && line_at(file, at)
          [found[0], found[1]] if found && found[0] == key
        end

      end

      # Whether the first line that begins at or after the byte position given is written with a key
      # at or above the key wanted, or there is no line there.
      def at_or_after?(file, position, key)

        found = line_at(file, position)
        found.nil? || found[0] >= key

      end

      # The line that begins at or after the byte position given: the key it is written with and the
      # offset that follows it. A position inside a line reads on to the beginning of the next one.
      def line_at(file, position)

        file.seek([position - 1, 0].max)
        file.gets if position.positive?
        line = file.gets
        return nil if line.nil?

        key, offset, = line.split(" ")
        [key, offset]

      end

      # Every line of an index that is not written in key order, by the key it is written with, or
      # nil for an index in key order, which the search answers and a reading of it need not.
      def unordered

        return @unordered if defined?(@unordered)

        @unordered = keys_in_order? ? nil : lines_by_key

      end

      # Whether the index is written in key order, which every edition's is and an extract of one
      # need not be. A key is cut from its line rather than the line split into fields, since this
      # is read only when a key the index does not hold is asked for, and a whole edition's index is
      # a lot of lines to cut up.
      def keys_in_order?

        previous = ""
        File.foreach(@path, mode: "rb").all? do |line|
          key = key_of(line)
          next true if key.nil?

          keep = previous <= key
          previous = key
          keep
        end

      end

      # Every line of the index, by the key it is written with, for an index that is not in order.
      def lines_by_key

        File.foreach(@path, mode: "rb").with_object({}) do |line, lines|
          key, offset, = line.split(" ")
          lines[key] = [key, offset] unless key.nil? || offset.nil?
        end

      end

      # The key a line of the index is written with: what comes before the space that ends it, or
      # nil for a line that holds no sense.
      def key_of(line)

        stop = line.index(" ")
        stop && line[0, stop]

      end

    end

  end

end
