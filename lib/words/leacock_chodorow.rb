# frozen_string_literal: true

# local includes
require_relative "taxonomy_depth"

module Words

  # The Leacock-Chodorow score of two senses: how far apart the shortest path leaves them, scaled by
  # the depth of the whole part of speech's taxonomy. The score is scaled logarithmically, so a
  # distance of none scores highest and a distance as wide as the taxonomy scores below zero. Only
  # two senses the data files write under one part of speech letter are scored, a satellite
  # adjective and the head adjective it hangs from among the pairs that are refused.
  #
  # The depth is the taxonomy's, read once for the dictionary and part of speech by TaxonomyDepth,
  # and the distance is the walk HypernymPaths already does, with a root simulated where the pair
  # needs one, which is every part of speech but nouns.
  #
  # The module is mixed into `Synset`, which reads one line of a data file and has no room for a
  # score of its own.
  module LeacockChodorow

    # How similar this sense is to another by Leacock-Chodorow. The pair must be written under one
    # part of speech letter, and a pair of different parts of speech is refused. The taxonomy's
    # depth for that part of speech is read, and the score is the negative logarithm of the shortest
    # path plus one over twice that depth, so a pair the path does not join, and a taxonomy whose
    # depth is none, both answer nil.
    #
    # @param [Synset] other The other sense.
    # @return [Float, nil] The score, or nil where no path joins the two senses or the depth is none.
    # @raise [ArgumentError] If the two senses are not written under one part of speech letter.
    # @raise [BadWordnetDataset] If the part of speech's depth cannot be read, which a dictionary
    #   whose hypernym pointers hold a cycle does.
    def leacock_chodorow_with(other)

      depth = TaxonomyDepth.of(@wordnet_connection, part_of_speech_letter_of(other))
      distance = HypernymPaths.distance_between(self, other)
      return nil if distance.nil? || depth.zero?

      -Math.log((distance + 1) / (2.0 * depth))

    end

    # The letter the two senses are written under, which Leacock-Chodorow is scaled by. A pair the
    # data files write under different letters is refused, a satellite adjective and a head
    # adjective among them.
    #
    # @param [Synset] other The other sense.
    # @return [String] The letter, such as "n".
    # @raise [ArgumentError] If the two senses are not written under one part of speech letter.
    def part_of_speech_letter_of(other)

      mine = @synset_hash["synset_type"]
      theirs = other.part_of_speech_letter
      return mine if mine == theirs

      raise ArgumentError, "Leacock-Chodorow scores two senses of one part of speech: #{mine.inspect} " \
                           "and #{theirs.inspect} are different parts of speech"

    end

  end

end
