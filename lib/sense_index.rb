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

    class << self

      # Reads the sense index of the dictionary in the directory given.
      #
      # @param [String, Pathname] directory The directory holding the dictionary's data files.
      # @return [SenseIndex] The sense index of that dictionary, empty when it ships none.
      def open(directory)
        new(directory)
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
      @by_offset = read
    end

    # The senses of a synset, in the order the dictionary numbers them.
    #
    # A synset id names its synset by the offset of its line, which is what the sense index
    # holds, so the part of speech letter it begins with is not needed to find them.
    #
    # @param [String] synset_id The id of the synset.
    # @return [Array<Hash>] The senses, each with its key, its number and its count.
    def senses(synset_id)
      @by_offset.fetch(offset_of(synset_id), []).sort_by { |sense| sense["number"] }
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

    def read
      path = File.join(@directory, "index.sense")
      return {} unless File.exist?(path)

      File.readlines(path, chomp: true).each_with_object({}) do |line, table|
        fields = line.split
        next if fields.length < 2

        sense = self.class.parse_line(line)
        next if sense.nil?

        (table[fields[1].to_i] ||= []) << sense
      end
    end

  end

end
