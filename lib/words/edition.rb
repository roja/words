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
      oewn_2025: "Open English WordNet 2025",
      oewn_2026: "Open English WordNet 2026"
    }.freeze
    # What a user may call an edition, as WORDS_EDITION or the edition argument: the reported name
    # with a hyphen in place of the point, and Open English WordNet's own short name.
    ALIASES = {
      "princeton-3.0" => :princeton_30,
      "princeton-3.1" => :princeton_31,
      "oewn-2025" => :oewn_2025,
      "oewn-2026" => :oewn_2026,
      "oewn" => :oewn_2026
    }.freeze
    # The year each Open English WordNet notice prints on the line that carries one, and the edition
    # that year names. The 2023, 2024 and 2025 releases all print "2023", so a notice that says
    # 2023 is told apart by its data files rather than by its notice, and only the 2025 release is
    # read; the other two are refused. A copy that prints its own year names the same release. A
    # year not here names no edition this version reads, and its dictionary is refused rather than
    # labelled with another year.
    OEWN_YEARS = {
      2025 => :oewn_2025,
      2026 => :oewn_2026
    }.freeze
    # The year the 2023, 2024 and 2025 releases all print, which tells the three apart only with the
    # data files below.
    AMBIGUOUS_YEAR = 2023
    # Where the 2025 release's noun data file begins the synset `dog`, and how the line begins. The
    # 2023 and 2024 releases hold another line's bytes at that offset, so a line starting there with
    # this id and these lemmas is the 2025 release's.
    DOG_OFFSET = 1_686_848
    # The bytes the 2025 release's line for `dog` begins with, which another release's line does not.
    DOG_LINE = "01686848 05 n 03 dog "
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

        from(notice, directory) || raise(BadWordnetDataset, unknown_message(directory, notice))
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

      # Open English WordNet carries Princeton's notice as well, so it is recognised first. Its
      # notice names the team in one place and the release's year in another, and the place that
      # names the team carries no year, so the year is read from the line that carries one. The
      # three releases that print 2023 are told apart by their data files: only the 2025 release
      # holds the line above at the offset it names, and the other two are refused rather than read
      # as it.
      def from(notice, directory)
        if /open english wordnet/i.match?(notice)
          year = open_english_year(notice)
          return :oewn_2025 if year == AMBIGUOUS_YEAR && dog_line_in?(directory)
          return nil if year == AMBIGUOUS_YEAR

          return OEWN_YEARS[year]
        end
        return :princeton_31 if /wordnet 3\.1/i.match?(notice)
        return :princeton_30 if /wordnet 3\.0/i.match?(notice)

        nil
      end

      # Whether the noun data file begins the 2025 release's line for `dog` at the offset it names.
      # The check reads one byte before the offset, so a line that only falls there is not mistaken
      # for one that starts there, and it reads the line only when that byte is a newline.
      def dog_line_in?(directory)
        path = File.join(directory, "data.noun")
        return false unless File.file?(path)

        File.open(path, "rb") do |file|
          return false if file.size <= DOG_OFFSET

          file.seek(DOG_OFFSET - 1)
          return false unless file.read(1) == "\n"

          file.read(DOG_LINE.bytesize) == DOG_LINE
        end
      end

      # The year an Open English WordNet notice prints, or nil when the notice carries none.
      def open_english_year(notice)
        year = notice[/open english wordnet (\d{4})/i, 1]
        year&.to_i
      end

      def no_index_message(directory)
        "Cannot read a WordNet dictionary in #{directory}: it holds no index.noun, index.verb, " \
          "index.adj or index.adv. Supported editions: #{NAMES.values.join(', ')}."
      end

      # What a directory whose notice names no edition this version reads says. A notice that names
      # Open English WordNet and a year this version does not read names that year, since the year
      # is what tells one release of the edition from another. The year the three releases share is
      # named with the reasons the copy cannot be told apart from them.
      def unknown_message(directory, notice)
        return ambiguous_message(directory) if open_english_year(notice) == AMBIGUOUS_YEAR

        "Cannot read a WordNet dictionary in #{directory}: the notice at the head of its index " \
          "files names #{named_by_notice(notice)}. Supported editions: #{NAMES.values.join(', ')}."
      end

      # What a directory whose notice says the year the 2023, 2024 and 2025 releases all print says
      # when its data files are not the 2025 release's: the notice cannot tell the three apart, and
      # only 2025 is read.
      def ambiguous_message(directory)
        "Cannot read a WordNet dictionary in #{directory}: its notice says Open English Wordnet " \
          "#{AMBIGUOUS_YEAR}, which the 2023, 2024 and 2025 releases all print, and its data files " \
          "are not the 2025 release's. Supported editions: #{NAMES.values.join(', ')}."
      end

      # What the notice names, in the words the refusal gives it: the year it prints, when this
      # version does not read that year, or the fact that it names no edition at all.
      def named_by_notice(notice)
        year = open_english_year(notice)
        return "no edition this version reads" if year.nil?

        "Open English WordNet #{year}, which this version does not read"
      end

    end

  end

end
