# frozen_string_literal: true

module Words

  # Recognises the edition of WordNet a directory holds, from the notice printed at the head of
  # every file WordNet ships.
  #
  # A directory whose notice names no edition this version reads is refused rather than guessed
  # at: a lookup that seeks to the wrong place finds nothing, or finds another word, and either
  # answer would be silent.
  class Edition

    # The parts of speech WordNet ships.
    POS = %w[noun verb adj adv].freeze
    # The editions this version reads, by the name each is reported under.
    NAMES = {
      princeton_30: "Princeton WordNet 3.0",
      princeton_31: "Princeton WordNet 3.1",
      oewn: "Open English WordNet"
    }.freeze
    # The notice sits at the head of the file, before the entries begin.
    NOTICE_LINES = 40

    class << self

      # The edition of the dictionary in the directory given.
      #
      # @param [String] directory The directory holding a dictionary's data files.
      # @return [Symbol] One of NAMES.
      # @raise [BadWordnetDataset] If the directory holds no dictionary this version can read.
      def of(directory)
        notice = notice_in(directory)
        raise BadWordnetDataset, no_index_message(directory) if notice.nil?

        from(notice) || raise(BadWordnetDataset, unknown_message(directory))
      end

      private

      # The numbered notice WordNet prints at the head of the files it ships.
      def notice_in(directory)
        path = POS.map { |pos| File.join(directory, "index.#{pos}") }.find { |file| File.exist?(file) }
        return nil unless path

        File.foreach(path).first(NOTICE_LINES).grep(/\A\s+\d+ /).join
      end

      # Open English WordNet carries Princeton's notice as well, so it is recognised first.
      def from(notice)
        return :oewn if /open english wordnet/i.match?(notice)
        return :princeton_31 if /wordnet 3\.1/i.match?(notice)
        return :princeton_30 if /wordnet 3\.0/i.match?(notice)

        nil
      end

      def no_index_message(directory)
        "Cannot read a WordNet dictionary in #{directory}: it holds no index.noun, index.verb, " \
          "index.adj or index.adv. Supported editions: #{NAMES.values.join(', ')}."
      end

      def unknown_message(directory)
        "Cannot read a WordNet dictionary in #{directory}: the notice at the head of its index " \
          "files names no edition this version reads. Supported editions: #{NAMES.values.join(', ')}."
      end

    end

  end

end
