# frozen_string_literal: true

module Words

  # The climb from a sense up the hypernym tree it hangs from: every path from a root of that tree
  # down to the sense, and how few and how many steps the climb to a root takes. A climb steps through
  # the senses a sense's `@` pointers name, followed by the ones its `@i` pointers name, each in the
  # order the data line writes them, which is the order NLTK climbs in.
  #
  # Hypernym pointers may hold a cycle, and Princeton WordNet 3.0's hold one around `restrain` and
  # `inhibit`: sixty verb senses climb into it. A sense inside a cycle hangs from no root, so the
  # climb refuses it rather than answering a path that never begins. Open English WordNet 2025 and
  # 2026 hold no cycle.
  #
  # The climb is mixed into `Synset`, which reads one line of a data file and has no room for a walk
  # of its own.
  module HypernymPaths

    # The id the simulated root is known by in the map of steps to a sense's ancestors. No data file
    # writes it, so it never names a real sense.
    ROOT_ID = "*ROOT*"

    class << self

      # Every path from a root of a sense's tree down to the sense. A sense with no parent answers
      # one path, which holds itself. Otherwise each parent answers its own paths, in the order the
      # parents are written, and the sense is appended to each of them.
      #
      # @param [Synset] synset The sense the paths are climbed to.
      # @param [Array<String>] ancestors The ids of the senses the climb has already met.
      # @return [Array<Array<Synset>>] The paths, each running from a root down to the sense and
      #   ending with it.
      # @raise [BadWordnetDataset] If the climb meets a sense it has already met.
      def paths_of(synset, ancestors)

        refuse_cycle(synset, ancestors)
        parents = parents_of(synset)
        return [[synset]] if parents.empty?

        parents.flat_map do |parent|
          paths_of(parent, ancestors + [synset.synset_id]).map { |path| path + [synset] }
        end

      end

      # The number of steps the shortest or the longest way from a root of a sense's tree down to
      # the sense takes, which is one more than the depth of its shallowest or deepest parent. A
      # sense with no parent answers 0.
      #
      # @param [Synset] synset The sense measured.
      # @param [Array<String>] ancestors The ids of the senses the climb has already met.
      # @param [Symbol] choice :min for the shortest way and :max for the longest.
      # @return [Integer] The depth.
      # @raise [BadWordnetDataset] If the climb meets a sense it has already met.
      def depth_of(synset, ancestors, choice)

        refuse_cycle(synset, ancestors)
        depths = parents_of(synset).map { |parent| depth_of(parent, ancestors + [synset.synset_id], choice) }
        return 0 if depths.empty?

        1 + (choice == :min ? depths.min : depths.max)

      end

      # Every sense a walk from one sense reaches by climbing its parents, the sense itself among
      # them. Each sense is met once, so a dictionary whose hypernym pointers hold a cycle is walked
      # without stepping into a sense already met.
      #
      # @param [Synset] synset The sense walked from.
      # @return [Array<Synset>] The sense itself and its ancestors.
      def ancestors_of(synset)

        reach_of(synset).values.map(&:first)

      end

      # The fewest steps the way up from a sense to each sense it reaches, the sense itself at 0.
      # With a simulated root, the root is added one step beyond the sense's farthest ancestor, so
      # that two senses whose trees do not meet share it and a distance between them can be
      # measured. The root is named by ROOT_ID, since a data file's ids are all that name a sense.
      #
      # @param [Synset] synset The sense walked from.
      # @param [Boolean] simulate_root Whether the root is added beyond the farthest ancestor.
      # @return [Hash{String => Integer}] The steps to each sense reached, by its id.
      def steps_to_ancestors(synset, simulate_root: false)

        steps = reach_of(synset).transform_values(&:last)
        steps[ROOT_ID] = steps.values.max + 1 if simulate_root && !steps.key?(ROOT_ID)
        steps

      end

      # The fewest steps a way from one sense up its hypernym tree and back down to another takes,
      # counted over the senses both reach. The same sense answers 0, and two senses that reach no
      # ancestor in common answer nil. A simulated root joins the trees of the two senses when either
      # is not a noun, as NLTK simulates one, so a verb, an adjective and a sense of another part of
      # speech can be measured against anything.
      #
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @param [Boolean] simulate_root Whether a root may be simulated to join the two trees.
      # @return [Integer, nil] The steps, or nil where the two share no ancestor.
      def distance_between(one, other, simulate_root: true)

        return 0 if one.synset_id == other.synset_id

        simulated = simulate_root && simulates_root?(one, other)
        mine = steps_to_ancestors(one, simulate_root: simulated)
        theirs = steps_to_ancestors(other, simulate_root: simulated)
        common = mine.keys & theirs.keys
        return nil if common.empty?

        common.map { |id| mine[id] + theirs[id] }.min

      end

      # Whether a root is simulated to join the trees of two senses: one that is not a noun hangs
      # from no single root, so its tree is joined to another's by a root beyond them both.
      #
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @return [Boolean] Whether the root is simulated.
      def simulates_root?(one, other)

        one.synset_type != :noun || other.synset_type != :noun

      end

      # The senses a walk up from one sense reaches, the sense itself among them, each with the
      # fewest steps the way up to it. The walk is breadth first, so the first time a sense is met
      # is by one of the shortest ways to it, and a sense already met is not walked out of again,
      # which a cycle of hypernym pointers never ends.
      #
      # @param [Synset] synset The sense walked from.
      # @return [Hash{String => Array}] Each sense reached with the fewest steps up to it, by its
      #   id.
      def reach_of(synset)

        reach = { synset.synset_id => [synset, 0] }
        queue = [synset]

        # Each reads the senses appended to it as it goes, so the walk goes on until it is done.
        queue.each do |current|
          parents_of(current).each do |parent|
            next if reach.key?(parent.synset_id)

            reach[parent.synset_id] = [parent, reach[current.synset_id].last + 1]
            queue << parent
          end
        end
        reach

      end

      # The senses among some that hang the most steps below a root, sorted by id. No sense answers
      # no senses.
      #
      # @param [Array<Synset>] synsets The senses to choose among.
      # @return [Array<Synset>] The deepest of them.
      # @raise [BadWordnetDataset] If the climb from one of them meets a sense it has already met.
      def deepest_of(synsets)

        return [] if synsets.empty?

        deepest = synsets.map(&:max_depth).max
        synsets.select { |synset| synset.max_depth == deepest }.sort_by(&:synset_id)

      end

      # The senses a climb from one sense steps through: the targets of its hypernym pointers, then
      # the targets of its instance hypernym pointers, each in the order the data line writes them.
      #
      # @param [Synset] synset The sense climbed from.
      # @return [Array<Synset>] Its parents.
      def parents_of(synset)

        synset.relations(:hypernym).map(&:destination) +
          synset.relations(:instance_hypernym).map(&:destination)

      end

      private

      # Refuses a climb that would step into a sense it has already met, since a cycle of hypernym
      # pointers names no root and a path through it would never begin. The sense met again is
      # named, so the dictionary's own line is found from the message.
      #
      # @param [Synset] synset The sense the climb is about to step into.
      # @param [Array<String>] ancestors The ids of the senses the climb has already met.
      # @raise [BadWordnetDataset] If the sense is one of them.
      def refuse_cycle(synset, ancestors)

        return unless ancestors.include?(synset.synset_id)

        raise BadWordnetDataset, "the climb met #{synset.synset_id} again: the hypernym pointers of " \
                                 "the dictionary hold a cycle, and no root of a sense inside one is reached"

      end

    end

    # Every path from a root of the hypernym tree down to this sense, as senses. A sense with no
    # parent answers one path, which holds itself, and the paths are answered in the order the data
    # lines write the parents they climb through.
    #
    # @return [Array<Array<Synset>>] The paths, each running from a root down to this sense and
    #   ending with it.
    # @raise [BadWordnetDataset] If the climb meets this sense again, which is what a dictionary
    #   whose hypernym pointers hold a cycle does.
    def hypernym_paths

      return @hypernym_paths if defined?(@hypernym_paths)

      @hypernym_paths = HypernymPaths.paths_of(self, [])

    end

    # The fewest steps the way from a root of the hypernym tree down to this sense takes: one more
    # than the depth of its shallowest parent, or none for a sense that has no parent.
    #
    # @return [Integer] The depth.
    # @raise [BadWordnetDataset] If the climb meets this sense again, which is what a dictionary
    #   whose hypernym pointers hold a cycle does.
    def min_depth

      return @min_depth if defined?(@min_depth)

      @min_depth = HypernymPaths.depth_of(self, [], :min)

    end

    # The most steps the way from a root of the hypernym tree down to this sense takes: one more
    # than the depth of its deepest parent, or none for a sense that has no parent.
    #
    # @return [Integer] The depth.
    # @raise [BadWordnetDataset] If the climb meets this sense again, which is what a dictionary
    #   whose hypernym pointers hold a cycle does.
    def max_depth

      return @max_depth if defined?(@max_depth)

      @max_depth = HypernymPaths.depth_of(self, [], :max)

    end

    # The senses that are ancestors of both this sense and another, the two senses themselves
    # among their own ancestors, narrowed to those that hang the most steps below a root. No common
    # ancestor answers no senses. A sense can be its own lowest common hypernym with one of its
    # descendants.
    #
    # @param [Synset] other The other sense.
    # @return [Array<Synset>] The lowest common hypernyms, sorted by synset id.
    def lowest_common_hypernyms(other)

      mine = HypernymPaths.ancestors_of(self).to_h { |synset| [synset.synset_id, synset] }
      common = HypernymPaths.ancestors_of(other).select { |synset| mine.key?(synset.synset_id) }
      HypernymPaths.deepest_of(common)
    rescue BadWordnetDataset
      # A sense inside a cycle of hypernym pointers hangs from no root, and neither does a sense
      # below it, so no depth is known for it to be ranked by.
      []
    end

    # The fewest steps a way from this sense up the hypernym tree and back down to another takes,
    # counted over the senses both reach. The same sense answers 0, and two senses that reach no
    # ancestor in common answer nil.
    #
    # @param [Synset] other The other sense.
    # @return [Integer, nil] The steps, or nil where the two share no ancestor.
    def shortest_path_distance(other)

      HypernymPaths.distance_between(self, other, simulate_root: false)

    end

    # The measures this similarity offers. Wu-Palmer, Leacock-Chodorow and the information content
    # measures are not among them: the last three are read from a corpus laid out by Princeton WordNet
    # 3.0's offsets, and no corpus could be found whose licence allowed one to be shipped.
    SIMILARITIES = %i[path].freeze

    # How similar this sense is to another, by one of the measures SIMILARITIES names. Path
    # similarity is one over the shortest path between the two, plus one, so a sense with itself
    # answers 1.0 and a farther sense answers a smaller score. A root is simulated to join the trees
    # of any pair either of which is not a noun, as NLTK simulates one, so senses of different parts
    # of speech are scored too.
    #
    # @param [Synset] other The other sense.
    # @param [Symbol] measure The measure to score by, currently only :path.
    # @return [Float, nil] The score, or nil where no path joins the two senses.
    # @raise [ArgumentError] If the measure is not one of SIMILARITIES.
    def similarity(other, measure)

      unless SIMILARITIES.include?(measure)
        raise ArgumentError, "no similarity measure named #{measure.inspect}; the measures offered " \
                             "are #{SIMILARITIES.map(&:inspect).join(', ')}"
      end

      distance = HypernymPaths.distance_between(self, other)
      distance.nil? ? nil : 1.0 / (distance + 1)

    end

  end

end
