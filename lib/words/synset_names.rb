# frozen_string_literal: true

module Words

  # The name NLTK gives a synset, which its measures rank equally deep candidates by: the synset's
  # first lemma as the data line writes it, the letter of its part of speech, and the place the
  # index lists it at under that lemma. Naming a synset is a walk of its own, as the climb up its
  # hypernym tree is.
  module SynsetNames

    class << self

      # The common ancestor of two senses that hangs the most steps below a root: the one NLTK's
      # Wu-Palmer picks as subsumer. The candidates are the ancestors both senses reach, each by
      # its id, sense and fewest steps from a root, and a simulated root is one of them, with a nil
      # sense. No candidate answers nil twice. The first sense is answered when it is among the
      # deepest candidates, and otherwise the deepest candidate whose NLTK synset name sorts first.
      #
      # The names are worked out only where more than one candidate is deepest, so a pair with one
      # subsumer reads no index line.
      #
      # @param [Array<Array(String, Synset, Integer)>] candidates The candidates.
      # @param [Synset] one The sense a tie is broken in favour of first.
      # @return [Array(String, Synset), Array(nil, nil)] The id and sense of the subsumer, the
      #   sense nil for the simulated root, or nil twice where there is no candidate.
      def subsumer(candidates, one)

        tied = deepest_ties(candidates)
        return [nil, nil] if tied.empty?

        (tied.size == 1 ? tied.first : first_named(tied, one)).first(2)

      end

      # The first of some equally deep candidates: the sense a tie is broken in favour of where it
      # is among them, otherwise the one whose NLTK synset name sorts first, the simulated root
      # standing by its id.
      #
      # @param [Array<Array(String, Synset, Integer)>] tied The equally deep candidates.
      # @param [Synset] one The sense a tie is broken in favour of first.
      # @return [Array(String, Synset, Integer)] The first candidate.
      def first_named(tied, one)

        tied.find { |id, _synset, _depth| id == one.synset_id } ||
          tied.min_by { |id, synset, _depth| synset ? nltk_name_of(synset) : id }

      end

      # The candidates that hang the most steps below a root, which are the ones a tie is broken
      # among.
      #
      # @param [Array<Array(String, Synset, Integer)>] candidates The candidates.
      # @return [Array<Array(String, Synset, Integer)>] The deepest of them.
      def deepest_ties(candidates)

        return [] if candidates.empty?

        deepest = candidates.map(&:last).max
        candidates.select { |_id, _synset, depth| depth == deepest }

      end

      # The name NLTK gives a synset: its first lemma as the data line writes it, in lower case,
      # then the part of speech letter the line writes, then its place among the synsets the index
      # lists for that lemma in that part of speech, counted from 1 and written with at least two
      # digits. Where the index lists no such place, which only a cut-down dictionary such as the
      # fixture has, the id stands in for the place, so every sense has a name.
      #
      # @param [Synset] synset The sense.
      # @return [String] The name.
      def nltk_name_of(synset)

        lemma = synset.words.first.downcase.tr(" ", "_")
        place = synset.index_place(lemma)
        number = place ? format("%02d", place) : synset.synset_id
        "#{lemma}.#{synset.part_of_speech_letter}.#{number}"

      end

    end

    # Where the sense stands among the synsets the index lists for one of its lemmas in its part
    # of speech, counted from 1, which is the place NLTK's synset name carries. A cut-down
    # dictionary whose index does not list it answers nil.
    #
    # @param [String] lemma The lemma to read the index entry of, in any case and with spaces or
    #   underscores.
    # @return [Integer, nil] The place, or nil where the index lists no such synset.
    def index_place(lemma = words.first)

      @wordnet_connection.index_place(synset_id, lemma, part_of_speech_letter)

    end

  end

end
