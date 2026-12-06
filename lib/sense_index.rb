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
  # unknown rather than absent, and a frequency is zero.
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
      by_synset.fetch([letter_of(synset_id), offset_of(synset_id)], []).sort_by { |sense| sense["number"] }
    end

    # The sense keys of the lemmas of a synset, one for each, in the order the lemmas are given.
    #
    # Every key is used once, so two lemmas spelled alike take the two keys that name them rather
    # than the same one twice.
    #
    # @param [String] synset_id The id of the synset.
    # @param [Array<String>] words The lemmas of the synset, as the data file writes them.
    # @return [Array<String, nil>] The key of each lemma, in order, or nil where the index names none.
    def keys_for(synset_id, words)
      unused = senses(synset_id).dup
      Array(words).map { |word| take_key(unused, synset_id, word) }
    end

    # The sense key of one lemma in a synset.
    #
    # @param [String] synset_id The id of the synset.
    # @param [String] lemma The lemma inside it, in any case and with spaces or underscores.
    # @return [String, nil] The sense key, or nil when the dictionary holds no such sense.
    def key_of(synset_id, lemma)
      wanted = self.class.normalise_lemma(lemma)
      senses(synset_id).each do |sense|
        key = self.class.lemma_of(sense["key"])
        return sense["key"] if self.class.normalise_lemma(key) == wanted
      end
      nil
    end

    # The number of times the senses of a synset were tagged in the semantic concordance.
    #
    # @param [String] synset_id The id of the synset.
    # @return [Integer] The count, zero when the dictionary ships no sense index.
    def count_of(synset_id)
      senses(synset_id).sum { |sense| sense["count"] }
    end

    # The number of times one lemma of a synset was tagged, which is the count a word's frequency
    # is made of. A synset carries the counts of every word it lists, and a lookup of one of them
    # takes only that one's.
    #
    # @param [String] synset_id The id of the synset.
    # @param [String] lemma The lemma inside it, in any case and with spaces or underscores.
    # @return [Integer] The count, zero when the synset holds no such sense.
    def count_of_lemma(synset_id, lemma)
      wanted = self.class.normalise_lemma(lemma)
      senses(synset_id)
        .select { |sense| self.class.normalise_lemma(self.class.lemma_of(sense["key"])) == wanted }
        .sum { |sense| sense["count"] }
    end

    # @return [true, false] Whether the dictionary ships a sense index.
    def present?
      File.exist?(File.join(@directory, "index.sense"))
    end

  private

    # The key for one lemma, taken out of the keys not yet used. A lemma whose key has been taken
    # already keeps the one key the index names for both, as it does for the letter "A" and the
    # word "a".
    def take_key(unused, synset_id, word)
      wanted = self.class.normalise_lemma(word)
      position = unused.index do |sense|
        self.class.normalise_lemma(self.class.lemma_of(sense["key"])) == wanted
      end
      return key_of(synset_id, word) if position.nil?

      unused.delete_at(position)["key"]
    end

    def offset_of(synset_id)
      synset_id.to_s[1..].to_i
    end

    # The part of speech a synset id is of, as the letter its senses are kept under.
    def letter_of(synset_id)
      LETTER_OF.fetch(synset_id.to_s[0, 1]) { synset_id.to_s[0, 1] }
    end

    # The senses of the dictionary, by the pair each is kept under, read the first time one is
    # asked for. A program that looks words up and reads their glosses never asks for a sense key or
    # a count, and so never pays for the read of a file of seven megabytes.
    #
    # @return [Hash] The senses, by part of speech letter and offset.
    def by_synset
      @by_synset ||= begin
        table = read
        fill_counts(table)
        table
      end
    end

    def read
      path = File.join(@directory, "index.sense")
      return {} unless File.exist?(path)

      File.readlines(path, chomp: true).each_with_object({}) do |line, table|
        sense = self.class.parse_line(line)
        next if sense.nil?

        (table[kept_under(sense["key"], line.split[1])] ||= []) << sense
      end
    end

    # The synset a sense belongs to, as the pair its senses are kept under: the letter of the part
    # of speech its key names, and the offset of the line it sits at.
    def kept_under(key, offset)
      [LETTER_OF[self.class.pos_of(key)], offset.to_i]
    end

    # Fills in the counts an edition's own sense index does not carry, from the cntlist beside it.
    #
    # Open English WordNet writes every count as zero, and has no concordance of its own; the counts
    # Princeton holds for its senses travel in a cntlist, in Princeton's own shape, carried across by
    # sense key. A count the index already holds is never replaced, so this can only add what the
    # edition lacks, and a sense no cntlist names keeps the count its index gives.
    def fill_counts(table)
      path = File.join(@directory, "cntlist")
      return unless File.exist?(path)

      counts = counts_in(path)
      return if counts.empty?

      table.each_value { |senses| senses.each { |sense| fill(sense, counts) } }
    end

    # The counts a cntlist holds, by sense key.
    def counts_in(path)
      counts = {}
      File.foreach(path) do |line|
        count, key, = line.split
        counts[key] = count.to_i if key
      end
      counts
    end

    # A sense whose index gives no count takes the one the cntlist carries for it, and a sense the
    # cntlist does not name keeps the count its index gives.
    def fill(sense, counts)
      return unless sense["count"].zero?

      carried = counts[sense["key"]]
      sense["count"] = carried if carried
    end

  end

end
