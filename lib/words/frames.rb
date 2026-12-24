# frozen_string_literal: true

module Words

  # The sentence frames a verb's data line names after its pointers: the number of the frame in
  # WordNet's table of frames, and the place of the lemma it belongs to, counting from one, which
  # is zero where the frame belongs to every lemma of the sense.
  module Frames

    # WordNet's table of sentence frames, numbered from one: the sentence each frame number stands
    # for, with `----s` where the verb goes. The dictionary's files name frames by number only.
    FRAME_SENTENCES = [
      "Something ----s",
      "Somebody ----s",
      "It is ----ing",
      "Something is ----ing PP",
      "Something ----s something Adjective/Noun",
      "Something ----s Adjective/Noun",
      "Somebody ----s Adjective",
      "Somebody ----s something",
      "Somebody ----s somebody",
      "Something ----s somebody",
      "Something ----s something",
      "Something ----s to somebody",
      "Somebody ----s on something",
      "Somebody ----s somebody something",
      "Somebody ----s something to somebody",
      "Somebody ----s something from somebody",
      "Somebody ----s somebody with something",
      "Somebody ----s somebody of something",
      "Somebody ----s something on somebody",
      "Somebody ----s somebody PP",
      "Somebody ----s something PP",
      "Somebody ----s PP",
      "Somebody's (body part) ----s",
      "Somebody ----s somebody to INFINITIVE",
      "Somebody ----s somebody INFINITIVE",
      "Somebody ----s that CLAUSE",
      "Somebody ----s to somebody",
      "Somebody ----s to INFINITIVE",
      "Somebody ----s whether INFINITIVE",
      "Somebody ----s somebody into V-ing something",
      "Somebody ----s something with something",
      "Somebody ----s INFINITIVE",
      "Somebody ----s VERB-ing",
      "It ----s that CLAUSE",
      "Something ----s INFINITIVE"
    ].freeze

    # The frames a data line names, in the order it writes them.
    #
    # @param [String, nil] line The line of the data file, or nil for a synset the dictionary holds
    #   nowhere.
    # @return [Array<Array(Integer, Integer)>, nil] A pair of the frame's number and the place of
    #   its lemma for each frame, or nil where the line itself is nil. A sense that is not a verb
    #   takes no frames and answers an empty array.
    def self.of(line)

      return nil if line.nil?

      parts = line.strip.split(" | ").first.split(" ")
      type = parts[2]
      parts.shift(4 + (parts[3].to_i(16) * 2))
      parts.shift(parts.shift.to_i * 4)
      type == "v" ? pairs_of(parts) : []

    end

    # The frame numbers that apply to one lemma of a sense: those the whole sense takes, and those
    # the lemma takes alone, in the order the line writes them.
    #
    # @param [Synset] synset The sense the frames belong to.
    # @param [Array<Array(Integer, Integer)>] frames The frames its line names.
    # @param [String, nil] lemma The lemma wanted, or nil for the frames the whole sense takes.
    # @return [Array<Integer>, nil] The frame numbers, or nil when the sense holds no such lemma.
    #   A sense that is not a verb takes no frames, with or without a lemma it holds.
    def self.ids(synset, frames, lemma)

      place = lemma.nil? ? 0 : place_of(synset.words, lemma)
      return nil if place.nil?
      return [] unless synset.synset_type == :verb

      frames.filter_map { |number, word_number| number if word_number.zero? || word_number == place }

    end

    # The sentence of each frame number, in the order the numbers are given.
    #
    # @param [Array<Integer>, nil] ids The frame numbers, or nil where the sense holds no such lemma.
    # @return [Array<String>, nil] The sentences, or nil for nil.
    def self.sentences(ids)

      ids&.filter_map { |number| FRAME_SENTENCES[number - 1] }

    end

    # Where a lemma stands in the list of a sense's words, counting from one, or nil when the
    # sense holds no such lemma.
    def self.place_of(words, lemma)

      index = words.index { |each| each.casecmp?(lemma.to_s) }
      index && index + 1

    end
    private_class_method :place_of

    # The frames of a line's tail: the count of them, then for each one the "+" that marks it, its
    # number in base ten, and the place of the lemma it belongs to in hexadecimal.
    def self.pairs_of(parts)

      Array.new(parts.shift.to_i) do
        parts.shift
        [parts.shift.to_i, parts.shift.to_i(16)]
      end

    end
    private_class_method :pairs_of

  end

end
