# frozen_string_literal: true

# local includes
require_relative "synset"

module Words

  # A word looked up in a dictionary: the senses it has, in each part of speech, and the base form
  # it was found under. A word that is also an inflection of another answers both.
  class Homographs

    # The part of speech each letter of the index files names.
    POS_TO_SYMBOL = { "n" => :noun, "v" => :verb, "a" => :adjective, "r" => :adverb }.freeze
    # The letter each part of speech is written with.
    SYMBOL_TO_POS = POS_TO_SYMBOL.invert.freeze

    # A question, its synsets, their count and their ids for each part of speech, defined once
    # here rather than on the class for every set of homographs built: #nouns? asks whether the
    # lemma is used as a noun, #nouns answers its noun senses.
    SYMBOL_TO_POS.each_key do |pos|

      define_method("#{pos}s?") do
        size(pos).positive?
      end

      define_method("#{pos}s") do
        synsets(pos)
      end

      define_method("#{pos}_count") do
        size(pos)
      end

      define_method("#{pos}_ids") do
        synset_ids(pos)
      end

    end

    def initialize(raw_homographs, wordnet_connection)

      @wordnet_connection = wordnet_connection
      @raw_homographs = raw_homographs

    end

    # How often each lemma was tagged in the semantic concordance, by part of speech, as the index
    # file records it. A word's frequency is what it was tagged as, and a sense's count is the counts
    # of its lemmas added up.
    #
    # @return [Array<Hash{Symbol => Integer}>] The counts, one for each part of speech it holds.
    def tagsense_counts

      @tagsense_counts ||= @raw_homographs["tagsense_counts"].split("|").map do |count|
        { POS_TO_SYMBOL[count[0, 1]] => count[1..].to_i }
      end

    end

    # The base form the homographs answer with. A word's base form can differ from one part of
    # speech to the next, since an inflection of a noun and an inflection of a verb can be spelt
    # the same way: "was" is a plural of "wa" and the past of "be".
    #
    # @param [Symbol, String, nil] pos A part of speech, or nil for the form the lookup prefers.
    # @return [String] The base form, with spaces for the underscores the index writes.
    def lemma(pos = nil)

      @lemma ||= @raw_homographs["lemma"].tr("_", " ")
      return @lemma if pos.nil?

      lemmas.fetch(letter_of(pos)) { @lemma }

    end

    # The base form this lookup answers with in each part of speech it holds, by the letter the
    # index writes that part of speech with.
    #
    # @return [Hash<String, String>] The base form of each part of speech.
    def lemmas

      @lemmas ||= (@raw_homographs["lemmas"] || {}).transform_values { |lemma| lemma.tr("_", " ") }

    end

    # The parts of speech the word is used in, each once.
    #
    # @return [Array<Symbol>] The parts of speech, such as [:noun, :verb].
    def available_pos

      @available_pos ||= synset_ids.map { |synset_id| POS_TO_SYMBOL[synset_id[0, 1]] }.uniq

    end

    # The word and the parts of speech it is used in, as one line: "bat, noun/verb".
    #
    # @return [String] The line.
    def to_s

      @to_s ||= [lemma, " #{available_pos.join('/')}"].join(",")

    end

    # How often the word was tagged in the semantic concordance, which is the count a word's
    # frequency in the corpus is made of. It is the count of the word asked for, or of the base
    # form it was found under, and not of the other words that share its synsets.
    #
    # A sense index counts every word of a synset, and the answer for one of them holds the counts
    # of the senses of that word inside it, so a synset is asked once however many senses of the
    # word it holds. The index files list that synset once for each of them: Open English WordNet
    # 2025 has 47 such entries, and counting one per listing answered `utopian` as 34 where the
    # edition tagged it 17 times.
    #
    # @param [Symbol, String] pos One part of speech, or :all for every one of them.
    # @return [Integer, nil] The count, or nil when the concordance never tagged the word in any
    #   part of speech asked for, which is also what a dictionary that ships no sense index
    #   answers. A count of zero is no count, so it is never answered as one.
    def frequency(pos = :all)

      counts = synset_ids(pos).uniq.filter_map do |synset_id|
        @wordnet_connection.lemma_frequency(synset_id, lemma(synset_id[0]))
      end
      counts.sum unless counts.empty?

    end

    # How many senses the word has.
    #
    # @param [Symbol, String] pos One part of speech, or :all for every one of them.
    # @return [Integer] The number of senses.
    def size(pos = :all)

      synset_ids(pos).size

    end

    # The senses themselves, each read from the dictionary as it is asked for.
    #
    # @param [Symbol, String] pos One part of speech, or :all for every one of them.
    # @return [Array<Synset>] The senses.
    def synsets(pos = :all)

      synset_ids(pos).map { |synset_id| Synset.new synset_id, @wordnet_connection, self }

    end

    # The ids of the senses, as the data files name them: the letter of the part of speech and the
    # byte offset the sense sits at.
    #
    # @param [Symbol, String] pos One part of speech, or :all for every one of them.
    # @return [Array<String>] The ids, such as "n02139199".
    def synset_ids(pos = :all)

      @synset_ids ||= @raw_homographs["synset_ids"].split("|")

      self.class.with_pos(@synset_ids, pos)

    end

    # The ids of one part of speech among those given, in the order given. A symbol such as :noun
    # and the letter the data files write, such as "n", both name a part of speech, and anything
    # else, :all included, answers every id. This is the one place the rule is written, so that a
    # list of ids that did not come from an index, such as the senses a sense evokes, is chosen from
    # by the same rule as the ones that did.
    #
    # @param [Array<String>] ids The ids to choose from.
    # @param [Symbol, String] pos The part of speech wanted, or :all.
    # @return [Array<String>] The ids of that part of speech, in the order given.
    def self.with_pos(ids, pos)

      return ids unless pos.is_a?(Symbol) || pos.is_a?(String)
      return ids if pos.to_sym == :all

      letter = SYMBOL_TO_POS[pos.to_sym] || pos.to_s

      ids.select { |synset_id| synset_id&.start_with?(letter) }

    end

    # What a program reading the word is shown: what the dictionary answered, before it was read
    # into this object.
    #
    # @return [String] The homographs as the dictionary's index answered them.
    def inspect

      @raw_homographs.inspect

    end

    alias word lemma
    alias pos available_pos
    alias senses synsets
    alias sense_ids synset_ids

    private

    # The letter a part of speech is written with in the index files and in a synset id. A
    # satellite adjective answers with the adjectives it hangs from.
    def letter_of(pos)

      letter = SYMBOL_TO_POS[pos.to_sym] || pos.to_s
      letter == "s" ? "a" : letter

    end

  end

end
