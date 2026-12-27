# frozen_string_literal: true

module Words

  # Where a synset stands among the synsets a dictionary's index lists for one of its lemmas in
  # its part of speech, which is the place NLTK's synset name carries.
  module IndexPlaces

    # Where a synset stands among the synsets the index lists for a lemma in a part of speech,
    # counted from 1, or nil when the index does not list it there.
    #
    # @param [String] synset_id The id of the synset.
    # @param [String] lemma The synset's first lemma, as the index writes it.
    # @param [String] letter The part of speech letter the data line writes.
    # @return [Integer, nil] The place, or nil where the index holds no listing.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def index_place(synset_id, lemma, letter)

      raise NoWordnetConnection, Words::NOT_CONNECTED unless connected?

      @dictionary.index_place(synset_id, lemma, letter)

    end

  end

end
