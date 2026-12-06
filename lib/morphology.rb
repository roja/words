# frozen_string_literal: true

module Words

  # Finds the base form of an inflected word, the way WordNet's own morphology does.
  #
  # A dictionary may ship exception lists beside its data files, `noun.exc` and the like, holding
  # one line for each form that the rules cannot reach: the form, then the base form or forms it
  # comes from ("mice mouse", "better good well"). A form the list holds is answered from the list
  # alone. A form it does not hold is detached by the rules WordNet documents, which take an
  # ending off and put the ending that replaces it on. Adverbs have no rules and no detachment.
  #
  # Where a dictionary ships no exception lists, the rules are all there is: Princeton's own
  # 3.0 archive holds only the data and index files, while the distribution built from it and
  # Open English WordNet both carry the lists.
  class Morphology

    # The parts of speech WordNet detaches forms for, as its files name them.
    POS = %w[noun verb adj adv].freeze

    # The rules of detachment: an ending, and the ending that replaces it, for each part of
    # speech. They are taken in the order written, and the base form a rule makes is only an
    # answer when the dictionary holds it.
    RULES = {
      "noun" => [["s", ""], ["ses", "s"], ["ves", "f"], ["xes", "x"], ["zes", "z"], ["ches", "ch"],
                 ["shes", "sh"], ["men", "man"], ["ies", "y"]],
      "verb" => [["s", ""], ["ies", "y"], ["es", "e"], ["es", ""], ["ed", "e"], ["ed", ""],
                 ["ing", "e"], ["ing", ""]],
      "adj" => [["er", ""], ["est", ""], ["er", "e"], ["est", "e"]],
      "adv" => []
    }.freeze

    class << self

      # Reads the exception lists of the dictionary in the directory given.
      #
      # @param [String, Pathname] directory The directory holding the dictionary's data files.
      # @return [Morphology] The morphology of that dictionary, with no lists when it ships none.
      def open(directory)
        new(directory)
      end

      # The line of an exception list as its form and the base forms it comes from.
      #
      # @param [String] line One line of an exception list.
      # @return [Array(String, Array<String>)] The form, and the base forms.
      def split_line(line)
        form, *bases = line.split
        [form, bases]
      end

    end

    # The exception lists, by part of speech.
    attr_reader :exceptions

    # @param [String, Pathname] directory The directory holding the dictionary's data files.
    def initialize(directory)
      @directory = File.expand_path(directory.to_s)
      @exceptions = POS.to_h { |pos| [pos, read_exceptions(pos)] }
    end

    # The base forms a word may come from, in the order WordNet tries them: those its exception
    # list holds, or else those the rules of detachment make.
    #
    # @param [String] term The word to find the base of.
    # @param [String, nil] pos One part of speech, or nil for every part of speech in turn.
    # @return [Array<String>] The base forms, which may be empty.
    def base_forms(term, pos = nil)
      term = term.to_s.downcase
      return POS.flat_map { |each| base_forms(term, each) }.uniq if pos.nil?

      listed = @exceptions.fetch(pos, {})[term]
      return listed.dup unless listed.nil?

      detached(term, pos)
    end

    # The base forms a word may come from in every part of speech, each with the part of speech
    # it was found for, in the order the answers are preferred. An exception list is the
    # dictionary's own answer about a form, and the rules are a reading of its ending, so a form
    # a list names comes before one a rule makes, whichever part of speech either belongs to.
    # Among the rules a longer ending is the more specific reading of the form, so it comes
    # first: "does" is the third person of "do" before it is a plural of "doe".
    #
    # @param [String] term The word to find the base forms of.
    # @return [Array<Array(String, String)>] Each base form with its part of speech.
    def base_forms_with_pos(term)
      term = term.to_s.downcase
      (listed_with_pos(term) + ruled_with_pos(term)).uniq
    end

    # Whether a word is a form the exception list of a part of speech holds.
    #
    # @param [String] term The word to look for.
    # @param [String] pos The part of speech.
    # @return [true, false] Whether the list holds the form.
    def listed?(term, pos)
      @exceptions.fetch(pos, {}).key?(term.to_s.downcase)
    end

  private

    # The base forms the exception lists name for a word, each with its part of speech.
    def listed_with_pos(term)
      POS.flat_map do |pos|
        @exceptions.fetch(pos, {}).fetch(term, []).map { |base| [base, pos] }
      end
    end

    # The base forms the rules make for a word, in every part of speech, the longest ending
    # first and a part of speech before the next.
    def ruled_with_pos(term)
      ruled = POS.each_with_index.flat_map do |pos, order|
        detached_with_endings(term, pos).each_with_index.map do |(base, ending), position|
          [base, pos, ending.length, order, position]
        end
      end
      ruled.sort_by { |_, _, length, order, position| [-length, order, position] }
           .map { |base, pos, _, _, _| [base, pos] }
    end

    # The base forms the rules of detachment make for a word in one part of speech, each with the
    # ending it detached.
    def detached_with_endings(term, pos)
      RULES.fetch(pos, []).filter_map do |ending, replacement|
        next unless term.end_with?(ending)

        base = term[0, term.length - ending.length] + replacement
        [base, ending] unless base == term || base.empty?
      end
    end

    # The base forms the rules of detachment make for a word in one part of speech.
    def detached(term, pos)
      detached_with_endings(term, pos).map(&:first).uniq
    end

    def read_exceptions(pos)
      path = File.join(@directory, "#{pos}.exc")
      return {} unless File.exist?(path)

      File.readlines(path, chomp: true).each_with_object({}) do |line, table|
        form, bases = self.class.split_line(line)
        next if form.nil? || form.empty? || bases.empty?

        table[form] = bases
      end
    end

  end

end
