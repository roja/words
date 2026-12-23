# frozen_string_literal: true

module Words

  # The depth of a whole part of speech's taxonomy: the longest climb from a root down to any sense
  # of that part of speech, which is the figure Leacock-Chodorow scales a path by. A noun is measured
  # as it stands; every other part of speech is measured one deeper, because it needs a simulated
  # root above the senses that hang from nothing.
  #
  # The figure is worked out by one sequential read of the part of speech's data file, following only
  # the `@` and `@i` pointers a climb follows and building no `Synset`. A part of speech is measured
  # once per dictionary and kept beside the dictionary's other shared tables, so a second reader of
  # the same dictionary in the same process does not walk it again. Nothing here is read when a
  # dictionary is opened: a program that looks words up and never asks for a depth never pays for one.
  #
  # A cycle of hypernym pointers names no root, so the walk refuses it rather than answering a climb
  # that never begins, which is what NLTK does and what Princeton WordNet 3.0's verb senses hold.
  #
  # @api private
  class TaxonomyDepth

    # The data file each part of speech letter is read from. A satellite adjective hangs from a head
    # adjective in the same file, and a satellite is listed under its own letter.
    FILES = { "n" => "noun", "v" => "verb", "a" => "adj", "s" => "adj", "r" => "adv" }.freeze

    # The pointer symbols a climb follows, which are the only pointers the walk reads.
    HYPERNYM = %w[@ @i].freeze

    # How many parts of speech's depths are held at once. A depth is read-only once it is worked out,
    # so the same one is handed to every reader of the same dictionary and part of speech.
    KEPT = 8

    # The depths already worked out, by the dictionary, part of speech and data file, and the lock
    # that guards them: a program that opens one dictionary per request reads a depth once.
    @depths = {}
    @lock = Mutex.new

    class << self

      # The depth of a part of speech's taxonomy in the dictionary the connection reads, worked out
      # the first time it is asked for and answered from the copy held for the dictionary after that.
      #
      # @param [PureWordnetConnection] connection The connection whose dictionary is read.
      # @param [String, Symbol] pos The letter of the part of speech: "n", "v", "a", "s" or "r".
      # @return [Integer] The depth, with a simulated root counted for every part of speech but nouns.
      # @raise [BadWordnetDataset] If the letter names no part of speech this reads, if the
      #   dictionary ships no data file for it, or if its hypernym pointers hold a cycle.
      def of(connection, pos)
        pos = pos.to_s
        refuse_letter(pos)
        directory = File.expand_path(connection.wordnet_path.to_s)
        key = key_for(directory, pos)
        held = @lock.synchronize { @depths[key] }
        held.nil? ? remember(key) { new(directory, pos).depth } : held
      end

      # The depth kept under the key given, or the one worked out by the block, which is then kept.
      #
      # @param [Array] key The key the depth is kept under.
      # @yieldreturn [Integer] The depth to work out.
      # @return [Integer] The depth.
      def remember(key)
        depth = yield
        @lock.synchronize do
          @depths.shift while @depths.size >= KEPT
          @depths[key] ||= depth
        end
      end

      # What a depth is remembered by: the directory it was read from, the part of speech, and its
      # data file as it stood, so that a dictionary rewritten in place is walked again rather than
      # answered from the copy of its former self.
      #
      # @param [String] directory The directory holding the dictionary's data files.
      # @param [String] pos The letter of the part of speech.
      # @return [Array] The key.
      def key_for(directory, pos)
        path = File.join(directory, FILES[pos].to_s)
        stat = begin
          File.stat(path)
        rescue SystemCallError
          nil
        end
        [directory, pos, stat&.mtime&.to_f, stat&.size]
      end

      # Refuses a part of speech letter this does not read, rather than answering a depth for a
      # data file that does not exist: a letter that names none would read no file and answer 0,
      # which is a figure Leacock-Chodorow would then divide by.
      #
      # @param [String] pos The letter of the part of speech.
      # @raise [BadWordnetDataset] If the letter names no part of speech this reads.
      def refuse_letter(pos)
        return if FILES.key?(pos)

        raise BadWordnetDataset, "#{pos.inspect} names no part of speech: the letters this reads " \
                                 "are #{FILES.keys.join(', ')}."
      end

    end

    # @param [String] directory The directory holding the dictionary's data files.
    # @param [String] pos The letter of the part of speech.
    def initialize(directory, pos)
      @directory = directory
      @pos = pos
    end

    # The depth of this part of speech, with a simulated root counted for every one but nouns.
    #
    # @return [Integer] The depth.
    # @raise [BadWordnetDataset] If the dictionary ships no data file for this part of speech, or
    #   the hypernym pointers hold a cycle.
    def depth
      parents, types = entries
      highest = starts_in(types).map { |offset| depth_at(offset, parents, {}) }.max || 0
      @pos == "n" ? highest : highest + 1
    end

    private

    # The data file this part of speech is read from.
    #
    # @return [String] The path.
    # @raise [BadWordnetDataset] If the dictionary ships no such file.
    def data_path
      path = File.join(@directory, "data.#{FILES[@pos]}")
      return path if File.exist?(path)

      raise BadWordnetDataset, "no #{File.basename(path)} in #{@directory}: the depth of the " \
                               "#{@pos.inspect} taxonomy is read from it, and this dictionary ships none"
    end

    # The parents each sense of the data file names, and the type each line is written with, by the
    # offset the sense sits at. A line that names no sense is passed over, as the notice at the head
    # of the file is.
    #
    # @return [Array<Hash>] The parents, and the types.
    def entries
      parents = {}
      types = {}
      File.foreach(data_path, mode: "rb") { |line| remember(line, parents, types) }
      [parents, types]
    end

    # Holds one line of the data file under the offset it sits at, where it holds a sense.
    #
    # @param [String] line One line.
    # @param [Hash] parents The parents of each sense, by its offset.
    # @param [Hash] types The type of each sense, by its offset.
    # @return [nil] Nothing.
    def remember(line, parents, types)
      entry = entry_of(line)
      return if entry.nil?

      offset, type, targets = entry
      parents[offset] = targets
      types[offset] = type
      nil
    end

    # One line of the data file, as the offset it sits at, its type and the hypernym offsets it
    # names, or nil for a line that holds no sense and for the notice at the head of the file.
    #
    # A line reads <offset> <lexical file> <type> <word count> <word> <lexical id> ... <pointer
    # count> <pointers...> | <gloss>, as Princeton's file format manual describes it.
    #
    # @param [String] line One line.
    # @return [Array(Integer, String, Array<Integer>), nil] The entry.
    def entry_of(line)
      fields = line.lstrip.split(" ")
      offset, _lexical, type, count = fields
      return nil if offset.nil? || !offset.match?(/\A\d{8}\z/) || !type.to_s.match?(/\A[nvasr]\z/)

      [offset.to_i, type, targets_in(fields, 4 + (2 * count.to_i(16)))]
    end

    # The offsets of the hypernym pointers a sense's line writes, in the order it writes them, read
    # from the run of four fields each pointer holds.
    #
    # @param [Array<String>] fields The fields of the line.
    # @param [Integer] first The field the pointer count is written in.
    # @return [Array<Integer>] The offsets.
    def targets_in(fields, first)
      count = fields[first].to_i
      return [] if count.zero?

      (0...count).filter_map do |index|
        at = first + 1 + (index * 4)
        fields[at + 1].to_i if HYPERNYM.include?(fields[at])
      end
    end

    # The senses this part of speech's depth is measured over: the satellites alone for "s", and
    # every sense of the data file for the others.
    #
    # @param [Hash] types The type of each sense, by its offset.
    # @return [Array<Integer>] The offsets.
    def starts_in(types)
      return types.select { |_offset, type| type == "s" }.keys if @pos == "s"

      types.keys
    end

    # The longest climb from a root down to one sense: one more than the deepest climb to a parent,
    # and none for a sense with no parent. A sense already measured is answered from the figure kept
    # for it.
    #
    # @param [Integer] offset The offset of the sense.
    # @param [Hash] parents The parents of each sense, by its offset.
    # @param [Hash] memo The depths already measured, by offset.
    # @param [Hash] stack The offsets the current climb has already met.
    # @return [Integer] The depth.
    def depth_at(offset, parents, memo, stack = {})
      return memo[offset] if memo.key?(offset)

      refuse_cycle(offset) if stack.key?(offset)
      stack[offset] = true
      found = parents[offset]
      depth = found.nil? || found.empty? ? 0 : found.map { |parent| depth_at(parent, parents, memo, stack) }.max + 1
      stack.delete(offset)
      memo[offset] = depth
    end

    # Refuses a climb that would step into a sense it has already met, since a cycle of hypernym
    # pointers names no root and the depth of the part of speech would never be worked out.
    #
    # @param [Integer] offset The offset of the sense met again.
    # @raise [BadWordnetDataset] Always.
    def refuse_cycle(offset)
      raise BadWordnetDataset, "the hypernym pointers of data.#{FILES[@pos]} hold a cycle at " \
                               "#{format('%08d', offset)}: no sense inside a cycle reaches a root, " \
                               "so the depth of the part of speech cannot be worked out"
    end

  end

end
