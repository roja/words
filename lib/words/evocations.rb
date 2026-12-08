# frozen_string_literal: true

module Words

  # The senses a sense evokes, with how strongly they do: the human judgements Princeton's evocation
  # release records, one entry for each sense rated as close to this one.
  #
  # The lists are in the release's own order, so the same sense answers in the same order on either
  # edition, and `means[i]` and `medians[i]` belong to `destination_keys[i]`.
  class Evocations

    # What is said the first time a sense asks for evocations and the release behind them is not
    # installed: what to fetch, and what a dictionary of its own says about a sense's company.
    NOT_INSTALLED = "sense evocations are read from Princeton's evocation release, which is not " \
                    "installed: run `words data install evocation`. A dictionary's own relations " \
                    "need no download, and are read with #relations, #derivationally_related_forms " \
                    "and #antonyms"

    class << self

      # The evocations of a sense, from the installed release.
      #
      # @param [Synset] sense The sense asked.
      # @return [Evocations, nil] The evocations, or nil when the release is not installed, which
      #   says once what to fetch, or when the release did not rate this sense, which says nothing.
      def of(sense)
        directory = Data::Evocation.directory
        if directory.nil?
          Deprecation.warn_once(NOT_INSTALLED)
          return nil
        end

        entries = Data::Evocation.for_directory(directory).entries_for(sense.sense_keys)

        entries.empty? ? nil : new(entries, sense)
      end

    end

    # @param [Array<Array(String, Float, Float)>] entries The destination's sense key, the mean and
    #   the median of the scores recorded for it.
    # @param [Synset] source The sense these belong to.
    def initialize(entries, source = nil)
      @entries = entries
      @source = source
    end

    # The sense these are the evocations of, when the sense that answered them is known.
    #
    # @return [Synset, nil]
    attr_reader :source

    # The mean of each pair's scores, in the release's order.
    #
    # @return [Array<Float>]
    def means
      @entries.map { |entry| entry[1] }
    end

    # The median of each pair's scores, in the release's order.
    #
    # @return [Array<Float>]
    def medians
      @entries.map { |entry| entry[2] }
    end

    # The sense key each entry's figure belongs to, in the same order.
    #
    # @return [Array<String>]
    def destination_keys
      @entries.map { |entry| entry[0] }
    end

    # How many senses were rated as close to this one.
    #
    # @return [Integer]
    def size
      @entries.length
    end

    alias length size

    def empty?
      @entries.empty?
    end

    # One entry as the three figures that belong together.
    #
    # @param [Integer] index The entry.
    # @return [Hash, nil] The key, mean and median, or nil when there is no such entry.
    def [](index)
      entry = @entries[index]
      return nil if entry.nil?

      { destination_key: entry[0], mean: entry[1], median: entry[2] }
    end

    # The first entry, or nil when there is none.
    #
    # @return [Hash, nil]
    def first
      self[0]
    end

    # The last entry, or nil when there is none.
    #
    # @return [Hash, nil]
    def last
      self[-1]
    end

    # Every entry, in the release's order.
    #
    # @return [Array<Hash>]
    def to_a
      @entries.map { |entry| { destination_key: entry[0], mean: entry[1], median: entry[2] } }
    end

  end

end
