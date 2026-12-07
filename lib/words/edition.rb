# frozen_string_literal: true

module Words

  # Recognises the edition of WordNet a directory holds, from the notice printed at the head of
  # every file WordNet ships, and names the edition a program may pin.
  #
  # A directory whose notice names no edition this version reads is refused rather than guessed
  # at: a lookup that seeks to the wrong place finds nothing, or finds another word, and either
  # answer would be silent.
  class Edition

    # The parts of speech WordNet ships.
    POS = %w[noun verb adj adv].freeze
    # The editions this version reads, by the name each is reported under. An edition is named with
    # its year because the answers of one edition are not the answers of another, and a program that
    # stores synset ids needs to know which one it read.
    NAMES = {
      princeton_30: "Princeton WordNet 3.0",
      princeton_31: "Princeton WordNet 3.1",
      oewn_2025: "Open English WordNet 2025"
    }.freeze
    # What a user may call an edition, as WORDS_EDITION or the edition argument: the reported name
    # with a hyphen in place of the point, and Open English WordNet's own short name.
    ALIASES = {
      "princeton-3.0" => :princeton_30,
      "princeton-3.1" => :princeton_31,
      "oewn-2025" => :oewn_2025,
      "oewn" => :oewn_2025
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

      # The name an edition is reported under, for a person to read.
      #
      # @param [Symbol, nil] edition The edition.
      # @return [String] The name, or a name for none.
      def name_of(edition)
        NAMES.fetch(edition, "no edition")
      end

      # The edition a name refers to. The names accepted are the reported ones with a hyphen in
      # place of the point, and Open English WordNet's short name.
      #
      # @param [Symbol, String] name The name given.
      # @return [Symbol] The edition.
      # @raise [BadWordnetDataset] If the name is not one this version reads.
      def named(name)
        return name if NAMES.key?(name)

        ALIASES.fetch(name.to_s.strip.downcase) do
          raise BadWordnetDataset, "no edition named #{name}: the editions this version reads are " \
                                   "#{ALIASES.keys.join(', ')}."
        end
      end

      # The edition a program pinned, or nil when it pinned none. WORDS_EDITION names it; an empty
      # value pins nothing, which is how a shell unsets it for one command.
      #
      # @return [Symbol, nil] The edition pinned.
      # @raise [BadWordnetDataset] If the variable names an edition this version does not read.
      def pinned
        text = ENV["WORDS_EDITION"].to_s
        text.empty? ? nil : named(text)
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
        return :oewn_2025 if /open english wordnet/i.match?(notice)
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
