# frozen_string_literal: true

module Words

  # A gloss as a dictionary's data files write it: the definition of a sense, then the examples it
  # quotes, and then the name of whoever the last of them was quoted from, in one string separated
  # by the punctuation that held them. This reads the definition back out of it.
  module Gloss

    # The characters a definition does not end with: the punctuation that held the examples.
    TRAILING = /[\s;,"'(]+\z/

    # A name a gloss gives after an example it quotes, which the example was quoted from: the
    # examples are gone by the time this is read, so what is left is the separators that held them
    # and the name. A gloss quotes several examples, and names the author after any of them, so
    # every one of these is taken off.
    ATTRIBUTION = /(?:[;,:]\s*)+-\s*[^;]*/

    class << self

      # The definition a gloss gives: what it says about the sense, without the examples it quotes
      # after it and without the names they were quoted from.
      #
      # @param [String, nil] text The gloss.
      # @return [String] The definition, empty where the gloss quotes an example before it says
      #   anything.
      def definition(text)

        text = without_attribution(without_examples(text.to_s))

        text.sub(TRAILING, "")

      end

      # A gloss with the names its examples were quoted from taken out of it.
      #
      # @param [String] text The gloss.
      # @return [String] What the gloss says without them.
      def without_attribution(text)

        text = text.gsub(ATTRIBUTION, "") while text.match?(ATTRIBUTION)

        text

      end

      # A gloss with the examples it quotes taken out. A quote the file left unpaired, as a few
      # glosses do, ends the definition: what follows it is an example the file did not close.
      #
      # @param [String] text The gloss.
      # @return [String] What the gloss says around its examples.
      def without_examples(text)

        text = text.gsub(/"[^"]*"/, "")

        text.include?('"') ? text.split('"').first.to_s : text

      end

    end

  end

end
