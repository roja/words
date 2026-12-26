# frozen_string_literal: true

# local includes
require_relative "relation"

module Words

  # The climb from a sense up the hypernym tree it hangs from: every path from a root of that tree
  # down to the sense, how few and how many steps the climb to a root takes, the roots themselves,
  # and the closure of any relation. A climb steps through the senses a sense's `@` pointers name,
  # followed by the ones its `@i` pointers name, each in the order the data line writes them, which
  # is the order NLTK climbs in.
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

        path_distance(one, other, simulate_root && simulates_root?(one, other))

      end

      # The fewest steps a way from one sense up its hypernym tree and back down to another takes,
      # counted over the senses both reach, with or without a simulated root joining them.
      #
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @param [Boolean] simulated Whether a root is added beyond the farthest ancestor.
      # @return [Integer, nil] The steps, or nil where the two share no ancestor.
      def path_distance(one, other, simulated)

        return 0 if one.synset_id == other.synset_id

        mine = steps_to_ancestors(one, simulate_root: simulated)
        theirs = steps_to_ancestors(other, simulate_root: simulated)
        common = mine.keys & theirs.keys
        return nil if common.empty?

        common.map { |id| mine[id] + theirs[id] }.min

      end

      # The Wu-Palmer score of two senses, the depth of the common ancestor they hang from shared
      # between the steps each lies below it, which are the shortest path distance to it, as NLTK
      # measures them. A common ancestor is chosen as NLTK chooses one: among the senses both reach,
      # the one whose fewest steps from a root is the most, and the first by id where two are
      # equally deep. The simulated root, which is one step above the farthest ancestor of a pair
      # either of which is not a noun, is a candidate too, and its depths are both 0. The score is
      # nil where no common ancestor is left, which is what a sense inside a cycle of hypernym
      # pointers answers, since no depth is known for it.
      #
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @return [Float, nil] The score, or nil where no common ancestor is found.
      def wu_palmer_between(one, other)

        simulated = simulates_root?(one, other)
        subsumer_id, subsumer = deepest_common_by_min_depth(one, other, simulated)
        subsumer_id.nil? ? nil : score_below(subsumer_id, subsumer, one, other, simulated)
      rescue BadWordnetDataset
        # A sense inside a cycle of hypernym pointers hangs from no root, so no depth is known for
        # it to be ranked by.
        nil
      end

      # The steps from each of two senses up to a common ancestor they hang from, scored as
      # Wu-Palmer scores them: twice the ancestor's depth shared between them. The steps a sense
      # lies below a real subsumer are the shortest path distance to it, as NLTK measures them, and
      # so may pass through another ancestor the two share rather than climbing straight to it.
      #
      # @param [String] subsumer_id The id of the subsumer, ROOT_ID for the simulated root.
      # @param [Synset, nil] subsumer The subsumer, nil for the simulated root.
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @param [Boolean] simulated Whether the simulated root joins the trees.
      # @return [Float, nil] The score, or nil where a sense does not reach the subsumer.
      def score_below(subsumer_id, subsumer, one, other, simulated)

        below = [one, other].map { |synset| path_distance(synset, subsumer, simulated) } if subsumer
        below ||= [one, other].map { |synset| steps_to_ancestors(synset, simulate_root: simulated)[subsumer_id] }
        return nil if below.include?(nil)

        depth = subsumer ? subsumer.max_depth + 1 : 1
        (2.0 * depth) / (below.sum + (2 * depth))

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

      # The common ancestor of two senses that hangs the most steps above a root, by the fewest
      # steps it takes: the one NLTK's Wu-Palmer picks as subsumer. The senses both reach are the
      # candidates, and the simulated root is one more, its fewest steps from a root being 0. The
      # first sense is answered when it is among the deepest candidates, and otherwise the one
      # with the least id, which is how NLTK breaks a tie without its synset names.
      #
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @param [Boolean] simulated Whether the simulated root is a candidate.
      # @return [Array(String, Synset), Array(nil, nil)] The id and sense of the subsumer, the
      #   sense nil for the simulated root, or nil twice where there is no candidate.
      # @raise [BadWordnetDataset] If the climb from a candidate meets a sense it has already met.
      def deepest_common_by_min_depth(one, other, simulated)

        candidates = common_candidates(one, other)
        candidates << [ROOT_ID, nil, 0] if simulated
        ranked = candidates.sort_by { |id, _synset, depth| [-depth, id == one.synset_id ? 0 : 1, id] }
        ranked.empty? ? [nil, nil] : ranked.first.first(2)

      end

      # The senses two senses both reach, each with the fewest steps the way from a root down to it,
      # which are the candidates for the common ancestor Wu-Palmer is scored by.
      #
      # @param [Synset] one A sense.
      # @param [Synset] other The other sense.
      # @return [Array<Array(String, Synset, Integer)>] Each common ancestor's id, sense and depth.
      # @raise [BadWordnetDataset] If the climb from one of them meets a sense it has already met.
      def common_candidates(one, other)

        mine = ancestors_of(one).to_h { |synset| [synset.synset_id, synset] }
        ancestors_of(other).select { |synset| mine.key?(synset.synset_id) }
                           .map { |synset| [synset.synset_id, synset, synset.min_depth] }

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

      # The roots of a sense's hypernym tree, found by walking up from it with a stack. A sense is
      # skipped when it has already been seen, and is a root when it has no parent; otherwise its
      # parents are stacked in the order the data line writes them, so the last is stepped through
      # first. A sense inside a cycle of hypernym pointers reaches no root, since the walk never
      # leaves the cycle and every sense it meets has been seen, and answers no root at all.
      #
      # @param [Synset] synset The sense whose roots are wanted.
      # @return [Array<Synset>] The roots, in the order the walk finds them.
      def roots_of(synset)

        roots = []
        seen = {}
        climb([synset], seen, roots)
        roots

      end

      # Every sense reachable from one sense by following pointers of one relation type, each
      # once, nearest first, and never the sense itself. A breadth-first walk takes senses from
      # the front of a queue and queues the destinations of the pointers it has not yet visited, so
      # a cycle is simply not followed.
      #
      # @param [Synset] synset The sense walked from.
      # @param [Symbol] type The relation type, such as :hypernym.
      # @return [Array<Synset>] The senses reached, nearest first.
      def closure_of(synset, type)

        reached = []
        visited = { synset.synset_id => true }
        drain(synset.relations(type).map(&:destination), type, visited, reached)
        reached

      end

      # Steps the stack of a root walk until it is empty: a sense already seen is skipped, a sense
      # with no parent is a root, and any other sense's parents are stacked in the order the data
      # line writes them.
      #
      # @param [Array<Synset>] stack The senses still to step through.
      # @param [Hash{String => true}] seen The ids of the senses already stepped through.
      # @param [Array<Synset>] roots The roots found so far.
      def climb(stack, seen, roots)

        until stack.empty?
          each = stack.pop
          next if seen[each.synset_id]

          seen[each.synset_id] = true
          parents = parents_of(each)
          parents.empty? ? roots << each : stack.concat(parents)
        end

      end

      # Steps the queue of a closure walk until it is empty: a sense already visited is skipped, any
      # other is reached, and the destinations of its pointers that are not yet visited are queued.
      #
      # @param [Array<Synset>] queue The senses still to step through, nearest first.
      # @param [Symbol] type The relation type followed.
      # @param [Hash{String => true}] visited The ids of the senses already reached.
      # @param [Array<Synset>] reached The senses reached so far.
      def drain(queue, type, visited, reached)

        until queue.empty?
          each = queue.shift
          next if visited[each.synset_id]

          visited[each.synset_id] = true
          reached << each
          queue.concat(each.relations(type).map(&:destination).reject { |dest| visited[dest.synset_id] })
        end

      end

      # The relation type a closure follows, by the name a caller gives it, which is the name a
      # call to `relations` accepts. The symbol a data file writes the type with is accepted too.
      #
      # @param [Symbol, String] type The relation type asked for.
      # @return [Symbol] The type.
      # @raise [ArgumentError] If the dictionary has no relation of that name.
      def relation_type_of(type)

        if Relation::SYMBOL_TO_RELATION.include?(type.to_sym)
          type.to_sym
        elsif Relation::RELATION_TO_SYMBOL.include?(type.to_s)
          Relation::RELATION_TO_SYMBOL[type.to_s]
        else
          raise ArgumentError, "no relation is named #{type.to_sym.inspect}"
        end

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

    # The measures this similarity offers. The information content measures are not among them:
    # they are read from a corpus laid out by Princeton WordNet 3.0's offsets, and no corpus could
    # be found whose licence allowed one to be shipped.
    SIMILARITIES = %i[path wup lch].freeze

    # How similar this sense is to another, by one of the measures SIMILARITIES names. Path
    # similarity is one over the shortest path between the two, plus one, so a sense with itself
    # answers 1.0 and a farther sense answers a smaller score. Wu-Palmer is twice the depth of the
    # common ancestor the two hang from, over the steps each lies below it added to that depth
    # twice, so the deepest shared ancestor counts for most. Leacock-Chodorow scales the shortest
    # path by the depth of the part of speech's whole taxonomy, so the two must share one part of
    # speech. A root is simulated to join the trees of any pair either of which is not a noun, as
    # NLTK simulates one, so path similarity and Wu-Palmer score senses of different parts of
    # speech too.
    #
    # @param [Synset] other The other sense.
    # @param [Symbol] measure The measure to score by, :path, :wup or :lch.
    # @return [Float, nil] The score, or nil where no path joins the two senses.
    # @raise [ArgumentError] If the measure is not one of SIMILARITIES, or a pair Leacock-Chodorow
    #   is asked to score does not share one part of speech.
    # @raise [BadWordnetDataset] If a part of speech's depth cannot be read.
    def similarity(other, measure)

      unless SIMILARITIES.include?(measure)
        raise ArgumentError, "no similarity measure named #{measure.inspect}; the measures offered " \
                             "are #{SIMILARITIES.map(&:inspect).join(', ')}"
      end

      return HypernymPaths.wu_palmer_between(self, other) if measure == :wup
      return leacock_chodorow_with(other) if measure == :lch

      distance = HypernymPaths.distance_between(self, other)
      distance.nil? ? nil : 1.0 / (distance + 1)

    end

    # The roots of the hypernym tree this sense hangs from, as senses. A sense that hangs from
    # nothing is its own root, and a verb can hang from more than one. A sense inside a cycle of
    # hypernym pointers reaches no root and answers none, since no root of it is reached.
    #
    # @return [Array<Synset>] The roots, in the order the walk finds them.
    def root_hypernyms

      HypernymPaths.roots_of(self)

    end

    # Every sense reachable from this sense by following one relation, each once, nearest first,
    # and this sense never. The walk is over the relation a caller names, as `relations` accepts
    # one: `closure(:hypernym)` follows `@` pointers only, so an instance answers none, and
    # `closure(:instance_hypernym)` follows `@i` pointers. A cycle is simply not followed.
    #
    # @param [Symbol, String] type The relation type, such as :hypernym.
    # @return [Array<Synset>] The senses reached, nearest first.
    # @raise [ArgumentError] If the dictionary has no relation of that name.
    def closure(type)

      HypernymPaths.closure_of(self, HypernymPaths.relation_type_of(type))

    end

  end

end
