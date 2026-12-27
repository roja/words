# frozen_string_literal: true

module Words

  # Reads a dictionary's lookup index from that dictionary's own files.
  #
  # WordNet's index files hold one entry per lemma, and the columns of an entry are the ones
  # Princeton's WordNet file format manual describes: the lemma, its part of speech, how many
  # synsets it has, how many pointer symbols follow, the sense and tag sense counts, and the
  # offsets of its synsets. The file is sorted by lemma, so a term is found by seeking to the
  # first entry whose lemma begins with the same characters and reading forward from there.
  # Where that entry sits differs from one edition to the next, so the positions are read from
  # the dictionary being opened rather than carried in this code. Reading them costs a pass over
  # the index files, so the result is kept in Words::IndexCache for the next reader of the same
  # files.
  class DictionaryIndex

    # The parts of speech WordNet ships, in the order a lookup reports them.
    POS = %w[noun verb adj adv].freeze

    # The dictionary the index was read from.
    attr_reader :directory
    # The edition of that dictionary, as Words::Edition names it.
    attr_reader :edition
    # The digest of the files the index was read from.
    attr_reader :fingerprint
    # The file the index is cached in, or nil when it is not cached.
    attr_reader :cache_path

    class << self

      # Opens the index of the dictionary in the directory given, from the dictionary's own
      # files or from the copy already cached for those files.
      #
      # @param [String, Pathname] directory The directory holding the dictionary's data files.
      # @param [String, nil] cache_dir Where to keep cached copies; nil keeps none.
      # @return [DictionaryIndex] The index of that dictionary.
      # @raise [BadWordnetDataset] If the directory holds no dictionary this version can read.
      def open(directory, cache_dir: IndexCache.default_dir)
        new(directory, cache_dir: cache_dir)
      end

      # The characters a term is looked up by: its first two, or itself when it has one.
      #
      # @param [String] term The term to look up.
      # @return [String] The characters the term's group of entries begins with.
      def key_for(term)
        term.length > 1 ? term[0, 2] : term
      end

      # How a term is written before it is looked for: the letters as they are, with no space
      # around it, and every run of space or underscore inside it written as the one underscore the
      # index files use. A caller may type the word with a space either side of it, or with two
      # between its words, and it is the same word.
      #
      # @param [String, nil] term The term as a caller wrote it.
      # @return [String] The term as the index writes it.
      def normalise(term)
        term.to_s.strip.gsub(/[\s_]+/, "_").downcase
      end

      # The lemma an index entry begins with.
      #
      # @param [String] line One line of an index file.
      # @return [String] The lemma that line holds.
      def lemma_of(line)
        line[/\A\S+/]
      end

    end

    # Reads the index of the dictionary in the directory given, caching it for the next reader.
    #
    # @param [String, Pathname] directory The directory holding the dictionary's data files.
    # @param [String, nil] cache_dir Where to keep cached copies; nil keeps none.
    def initialize(directory, cache_dir: IndexCache.default_dir)
      @directory = File.expand_path(directory.to_s)
      @edition = Edition.of(@directory)
      @fingerprint = IndexCache.fingerprint(@directory)
      @cache_path = cache_dir && File.join(cache_dir.to_s, "#{@fingerprint}.index.json")
      @prefixes = IndexCache.read(@cache_path, @directory)
      @from_cache = !@prefixes.nil?
      @prefixes ||= build
      IndexCache.write(@cache_path, @prefixes) unless @from_cache
    end

    # @return [true, false] Whether the index was read from the cache rather than built from files.
    def from_cache?
      @from_cache
    end

    # The homographs of a term, in the shape the connectors hand to Words::Homographs.
    #
    # @param [String] term The term to look up, in any case and with spaces or underscores.
    # @param [String, nil] pos One part of speech to read, or nil for all of them. A base form the
    #   morphology reached through one part of speech is read in that part of speech alone, since
    #   that is what the form is an inflection of.
    # @return [Hash, nil] The homographs, or nil when the dictionary holds no such term.
    def homographs(term, pos: nil)
      term = self.class.normalise(term)
      return nil if term.empty?

      parts = pos.nil? ? POS : [pos]
      entries = parts.map { |each| entry(each, term) }.compact
      homograph_hash(term, entries) unless entries.empty?
    end

    # Where a synset stands among the synsets the index lists for a lemma in a part of speech,
    # counted from 1, or nil when the entry does not list it. A satellite adjective is listed in
    # the adjective file under the same eight digits its id carries.
    #
    # @param [String] synset_id The id of the synset, such as "n10023039".
    # @param [String] lemma The lemma to read the entry of, in any case and with spaces or
    #   underscores.
    # @param [String] letter The part of speech letter the data line writes.
    # @return [Integer, nil] The place, or nil where the index lists no such synset.
    def index_place(synset_id, lemma, letter)
      pos = { "n" => "noun", "v" => "verb", "a" => "adj", "s" => "adj", "r" => "adv" }[letter]
      return nil if pos.nil?

      found = entry(pos, self.class.normalise(lemma))
      return nil if found.nil?

      place = found.last.index(synset_id[1..])
      place && place + 1
    end

    # Whether a part of speech holds any entry whose lemma begins the way a term does. A caller
    # that has a candidate word to try, such as a base form the morphology made, can ask this
    # first and skip the read of a file that holds no such entry.
    #
    # @param [String] term The word to look for.
    # @return [true, false] Whether any part of speech holds an entry in the term's group.
    def group?(term)
      term = self.class.normalise(term)
      return false if term.empty?

      key = self.class.key_for(term)
      POS.any? { |pos| @prefixes[pos]&.key?(key) }
    end

    private

    # The homographs hash the connectors expect, from the entries a term was found under.
    def homograph_hash(term, entries)
      { "lemma" => term,
        "tagsense_counts" => entries.map { |letter, tagsense, _| "#{letter}#{tagsense}" }.join("|"),
        "synset_ids" => synset_ids(entries).join("|") }
    end

    def synset_ids(entries)
      entries.flat_map { |letter, _, offsets| offsets.map { |offset| "#{letter}#{offset}" } }
    end

    # The entry holding a term in one part of speech: its letter, tag sense count and the
    # offsets of its synsets.
    def entry(pos, term)
      offsets = @prefixes[pos]
      return nil if offsets.nil?

      key = self.class.key_for(term)
      offset = offsets[key]
      offset && entry_at(pos, offset, key, term)
    end

    def entry_at(pos, offset, key, term)
      line = nil
      File.open(index_path(pos), "rb:UTF-8") do |file|
        file.seek(offset)
        line = line_for(file, key, term)
      end
      line && split_entry(line)
    end

    # The entry that names a term, reading forward from where its group of entries begins.
    def line_for(file, key, term)
      while (line = file.gets)
        break unless line.start_with?(key)
        return line if self.class.lemma_of(line) == term

        break if key.length == 1 # a term of one character sorts first in its group
      end
      nil
    end

    # An index entry as its part of speech letter, tag sense count and synset offsets. An entry
    # reads <lemma> <pos> <synset count> <pointer count> <pointers...> <sense count>
    # <tag sense count> <offsets...>.
    def split_entry(line)
      fields = line.split(" ")
      pointer_count = fields[3].to_i
      [fields[1], fields[pointer_count + 5], fields[(pointer_count + 6), fields[2].to_i]]
    end

    # Where each group of entries begins, by the characters its lemmas start with.
    def build
      POS.each_with_object({}) do |pos, table|
        path = index_path(pos)
        table[pos] = prefix_offsets(path) if File.exist?(path)
      end
    end

    def prefix_offsets(path)
      offsets = {}
      File.open(path, "rb:UTF-8") do |file|
        while (line = file.gets)
          key = group_key(line)
          next unless key

          offsets[key] ||= file.pos - line.bytesize
        end
      end
      offsets
    end

    # The characters an entry's lemma is grouped by: its first two, or itself when it has one.
    # A line that is not an entry, such as the notice at the head of the file, has no key.
    #
    # A lemma may hold letters that are not ASCII, so the characters of a line are counted as
    # characters and never as bytes: a byte looked for at a character's position lands inside a
    # letter such as "ñ", and the lemma was then never offered under any key.
    #
    # An open reads every line of every index file, so this is asked of the whole dictionary once:
    # the lemma's end is found by looking for the space that follows it and the part of speech is
    # read as one byte, which leaves the answer as it was and takes half the time the two patterns
    # it replaces did.
    def group_key(line)
      return nil if line.getbyte(0) <= 32 # the notice is indented, and a blank line is no entry

      stop = line.index(" ")
      return nil if stop.nil?

      letter = line[stop + 1]
      return nil unless letter && ("a".."z").cover?(letter)

      stop > 1 ? line[0, 2] : line[0, 1]
    end

    def index_path(pos)
      File.join(@directory, "index.#{pos}")
    end

  end

end
