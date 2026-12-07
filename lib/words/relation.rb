# frozen_string_literal: true

# local includes
require_relative "synset"

module Words

  # One pointer from a sense to another, as a data file writes it: the type of the relation, the
  # sense it points at, and, for a pointer between words rather than senses, which word of each
  # sense it holds between.
  class Relation

    # The pointer types the data files write, by the symbol each is written with.
    RELATION_TO_SYMBOL = {
      "-c" => :member_of_this_domain_topic, "+" => :derivationally_related_form, "%p" => :part_meronym,
      "~i" => :instance_hyponym, "@" => :hypernym, ";r" => :domain_of_synset_region, "!" => :antonym,
      "#p" => :part_holonym, "%s" => :substance_meronym, ";u" => :domain_of_synset_usage,
      "-r" => :member_of_this_domain_region, "#s" => :substance_holonym, "=" => :attribute,
      "-u" => :member_of_this_domain_usage, ";c" => :domain_of_synset_topic, "%m" => :member_meronym,
      "~" => :hyponym, "@i" => :instance_hypernym, "#m" => :member_holonym, "$" => :verb_group,
      ">" => :cause, "*" => :entailment, "\\" => :pertainym, "<" => :participle_of_verb,
      "&" => :similar_to, "^" => :see_also
    }.freeze
    # The same types, by the name a caller asks for one by.
    SYMBOL_TO_RELATION = RELATION_TO_SYMBOL.invert.freeze

    def initialize(relation_construct, source_synset, wordnet_connection)

      @wordnet_connection = wordnet_connection
      @symbol, @dest_synset_id, @pos, @source_dest = relation_construct.split(".")
      @dest_synset_id = @pos + @dest_synset_id
      @symbol = RELATION_TO_SYMBOL[@symbol]
      @source_synset = source_synset

    end

    # Whether the pointer holds between two senses rather than between two words of them: the data
    # files write the two words of a pointer that holds between words, and zeros where it holds
    # between the senses themselves.
    #
    # @return [true, false] Whether it holds between senses.
    def is_semantic?

      @source_dest == "0000"

    end

    # The word of the sense this pointer starts from, or nil where it holds between senses rather
    # than between words.
    #
    # @return [String, nil] The word.
    def source_word

      return nil if is_semantic?
      @source_word ||= @source_synset.words[@source_dest[0..1].to_i(16) - 1]

    end

    # The word of the sense this pointer points at, or nil where it holds between senses rather
    # than between words.
    #
    # @return [String, nil] The word.
    def destination_word

      return nil if is_semantic?
      @destination_word ||= destination.words[@source_dest[2..3].to_i(16) - 1]

    end

    def relation_type?(type)

      return false if type.nil?

      if SYMBOL_TO_RELATION.include?(type.to_sym)
        type.to_sym == @symbol
      elsif RELATION_TO_SYMBOL.include?(type.to_s)
        RELATION_TO_SYMBOL[type.to_s] == @symbol
      else
        false
      end

    end

    # What the pointer says about the sense it starts from: that it is a hypernym of the one it
    # points at, that it is derived from it, and so on.
    #
    # @return [Symbol] The type, such as :hypernym or :derivationally_related_form.
    def relation_type

      @symbol

    end

    # The sense this pointer points at.
    #
    # @return [Synset] The sense.
    def destination

      @destination ||= Synset.new(@dest_synset_id, @wordnet_connection, nil)

    end

    # The pointer as a sentence, naming its type, both senses it holds between, and the word of
    # each sense where it holds between words.
    #
    # @return [String] The sentence.
    def to_s

      @to_s ||= if is_semantic?
                  "Semantic #{name_of(relation_type)} relation between #{@source_synset.synset_id} " \
                    "and #{@dest_synset_id}"
                else
                  "#{name_of(relation_type).capitalize} relation between #{@source_synset.synset_id}'s " \
                    "word \"#{source_word}\" and #{@dest_synset_id}'s word \"#{destination_word}\""
                end

    end

    # A relation type as it is written in a sentence: an underscore stands for the space between
    # the words of its name.
    def name_of(type)

      type.to_s.tr("_", " ")

    end

    # What a program reading the pointer is shown: its type, the sense it points at, the part of
    # speech, and the two words it holds between where it holds between words.
    #
    # @return [String] The pointer, as it was read from the data file.
    def inspect

      { symbol: @symbol, dest_synset_id: @dest_synset_id, pos: @pos, source_dest: @source_dest }.inspect

    end

  end

end
