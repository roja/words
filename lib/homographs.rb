# frozen_string_literal: true

# local includes
require File.join(File.dirname(__FILE__), "synset.rb")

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

    def available_pos

      @available_pos ||= synset_ids.map { |synset_id| POS_TO_SYMBOL[synset_id[0, 1]] }.uniq

    end

    def to_s

      @to_s ||= [lemma, " #{available_pos.join('/')}"].join(",")

    end

    # How often the word was tagged in the semantic concordance, which is the count a word's
    # frequency in the corpus is made of. It is the count of the word asked for, or of the base
    # form it was found under, and not of the other words that share its synsets. A dictionary
    # that ships no sense index answers zero.
    #
    # @param [Symbol, String] pos One part of speech, or :all for every one of them.
    # @return [Integer] The count.
    def frequency(pos = :all)

      synset_ids(pos).sum { |synset_id| @wordnet_connection.lemma_frequency(synset_id, lemma(synset_id[0])) }

    end

    def size(pos = :all)

      synset_ids(pos).size

    end

    def synsets(pos = :all)

      synset_ids(pos).map { |synset_id| Synset.new synset_id, @wordnet_connection, self }

    end

    def synset_ids(pos = :all)

      @synset_ids ||= @raw_homographs["synset_ids"].split("|")

      if SYMBOL_TO_POS.include?(pos.to_sym)
        @synset_ids.select { |synset_id| synset_id[0, 1] == SYMBOL_TO_POS[pos.to_sym] }
      elsif POS_TO_SYMBOL.include?(pos.to_s)
        @synset_ids.select { |synset_id| synset_id[0, 1] == pos.to_s }
      else
        @synset_ids
      end

    end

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
