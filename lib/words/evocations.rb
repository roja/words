# frozen_string_literal: true

module Words

  # The senses a sense evokes, with how strongly they do: the human judgements Princeton's evocation
  # release records, one entry for each sense rated as close to this one.
  #
  # The lists are in the release's own order, so the same sense answers in the same order on either
  # edition, and `means[i]` and `medians[i]` belong to `destination_keys[i]`. An entry is answered in
  # the shape version 0.4.6 answered, with `:destination` the sense it points at, and adds the sense
  # key beside it, since a key names the same sense in whichever edition a program reads.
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
      # @param [PureWordnetConnection, nil] connection The connection the sense was read through,
      #   which is what a destination is read back through: the release names a destination by sense
      #   key, and a key is not an id, so the sense it names is found in the dictionary itself.
      # @return [Evocations, nil] The evocations, or nil when the release is not installed, which
      #   says once what to fetch, or when the release did not rate this sense, which says nothing.
      def of(sense, connection = nil)
        directory = Data::Evocation.directory
        if directory.nil?
          Deprecation.warn_once(NOT_INSTALLED)
          return nil
        end

        entries = Data::Evocation.for_directory(directory).entries_for(sense.sense_keys)

        entries.empty? ? nil : new(entries, sense, connection)
      end

    end

    # @param [Array<Array(String, Float, Float)>] entries The destination's sense key, the mean and
    #   the median of the scores recorded for it.
    # @param [Synset] source The sense these belong to.
    # @param [PureWordnetConnection, nil] connection The connection to read a destination through.
    def initialize(entries, source = nil, connection = nil)
      @entries = entries
      @source = source
      @connection = connection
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

    # The id of the sense each entry points at, in the release's order, as the data files name one:
    # the letter of its part of speech and the byte offset it sits at. A key the edition being read
    # does not hold answers nil rather than an id belonging to some other sense.
    #
    # @param [Symbol, String] pos The part of speech wanted, a symbol such as :noun or the letter the
    #   data files write, such as "n", or :all for every entry.
    # @return [Array<String, nil>] The ids.
    def destination_ids(pos = :all)
      Homographs.with_pos(resolved_ids, pos)
    end

    # The senses each entry points at, in the release's order, each read from the dictionary the
    # sense was read from.
    #
    # @param [Symbol, String] pos The part of speech wanted, or :all for every entry.
    # @return [Array<Synset>] The senses.
    def destinations(pos = :all)
      destination_ids(pos).map { |synset_id| synset_of(synset_id) }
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

    # One entry as the figures that belong together: the sense it points at, its sense key, and the
    # mean and median of the scores recorded for it.
    #
    # @param [Integer] index The entry.
    # @return [Hash, nil] The entry, or nil when there is no such entry.
    def [](index)
      entry = @entries[index]
      return nil if entry.nil?

      { destination: synset_of(resolved_ids[index]), destination_key: entry[0], mean: entry[1],
        median: entry[2] }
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
      Array.new(size) { |index| self[index] }
    end

    # The sentence 0.4.6 answered for a set of evocations, which says how many there are and what
    # they are the evocations of.
    #
    # @return [String]
    def to_s
      "#{size} evocations from the #{@source}"
    end

    private

    # The id of each entry's destination, read once: a set of evocations answers its ids, its senses
    # and its entries from the same reading, and a program that asks for two of those three must not
    # make the dictionary answer twice.
    def resolved_ids
      @resolved_ids ||= resolve_ids
    end

    # Reads each entry's key against the dictionary. The release names a destination by sense key,
    # which is not an id, so the senses of the key's lemma are read and the one holding the key is
    # the destination. The keys are grouped by lemma, since several destinations of one sense are
    # often lemmas of the same word, and each group costs one lookup of that word.
    def resolve_ids
      return Array.new(size) if @connection.nil?

      found = {}
      keys_by_lemma.each { |lemma, keys| resolve_lemma(lemma, keys, found) }
      @entries.map { |entry| found[entry[0]] }
    end

    # Each entry's key, kept together with the others that name the same lemma.
    def keys_by_lemma
      @entries.map { |entry| entry[0] }.group_by { |key| SenseIndex.lemma_of(key) }
    end

    # Files every key of one lemma under the id of the sense that holds it, reading that lemma's
    # senses once.
    def resolve_lemma(lemma, keys, found)
      return if lemma.to_s.empty?

      remaining = keys.dup
      senses_of(lemma).each do |synset_id, sense_keys|
        take_found(remaining, sense_keys, synset_id, found)
        break if remaining.empty?
      end
    end

    # Records the id for each key the sense is named by, and forgets those keys.
    def take_found(remaining, sense_keys, synset_id, found)
      remaining.select { |key| sense_keys.include?(key) }.each do |key|
        found[key] = synset_id
        remaining.delete(key)
      end
    end

    # Each sense of a lemma and the keys it is named by, as the dictionary answers them.
    def senses_of(lemma)
      answered = @connection.homographs(lemma)
      return [] if answered.nil?

      homographs = Homographs.new(answered, @connection)
      homographs.synset_ids.map do |synset_id|
        sense = Synset.new(synset_id, @connection, homographs)
        [synset_id, sense.sense_keys]
      end
    rescue BadWordnetDataset, NoWordnetConnection
      # A dictionary that cannot answer for a lemma answers no destination for it, which is what an
      # edition that does not hold the sense says too.
      []
    end

    # The sense one id names, or nil when there is no id or no connection to read it through.
    def synset_of(synset_id)
      return nil if synset_id.nil? || @connection.nil?

      Synset.new(synset_id, @connection, nil)
    end

  end

end
