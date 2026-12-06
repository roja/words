# coding: utf-8

# local includes
require File.join(File.dirname(__FILE__), 'synset.rb')

module Words

  class Homographs

    POS_TO_SYMBOL = {"n" => :noun, "v" => :verb, "a" => :adjective, "r" => :adverb}
    SYMBOL_TO_POS = POS_TO_SYMBOL.invert

    # A question, its synsets, their count and their ids for each part of speech, defined once
    # here rather than on the class for every set of homographs built: #nouns? asks whether the
    # lemma is used as a noun, #nouns answers its noun senses.
    SYMBOL_TO_POS.keys.each do |pos|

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

      @tagsense_counts ||= @raw_homographs["tagsense_counts"].split('|').map { |count| { POS_TO_SYMBOL[count[0, 1]] => count[1..-1].to_i }  }

    end

    def lemma

      @lemma ||= @raw_homographs["lemma"].gsub('_', ' ')

    end

    def available_pos

      @available_pos ||= synset_ids.map { |synset_id| POS_TO_SYMBOL[synset_id[0, 1]] }.uniq

    end

    def to_s

      @to_s ||= [lemma, " " + available_pos.join("/")].join(",")

    end

    # How often the senses of a word were tagged in the semantic concordance, which is the count
    # a word's frequency in the corpus is made of. A dictionary that ships no sense index answers
    # zero.
    #
    # @param [Symbol, String] pos One part of speech, or :all for every one of them.
    # @return [Integer] The count.
    def frequency(pos = :all)

      synsets(pos).sum(&:frequency)

    end

    def size(pos = :all)

      synset_ids(pos).size

    end

    def synsets(pos = :all)

      synset_ids(pos).map { |synset_id| Synset.new synset_id, @wordnet_connection, self }

    end

    def synset_ids(pos = :all)

      @synset_ids ||= @raw_homographs["synset_ids"].split('|')

      case
      when SYMBOL_TO_POS.include?(pos.to_sym)
        @synset_ids.select { |synset_id| synset_id[0, 1] == SYMBOL_TO_POS[pos.to_sym] }
      when POS_TO_SYMBOL.include?(pos.to_s)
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

  end

end
