# frozen_string_literal: true

# local includes
require_relative "relation"
require_relative "gloss"
require_relative "lexical_category"
require_relative "hypernym_paths"
require_relative "leacock_chodorow"
require_relative "frames"

module Words

  # One sense of a word: the lemmas it holds, the definition and examples it carries, the sense
  # keys its lemmas are named by, and the relations it has to other senses.
  #
  # A synset is built from one line of a dictionary's data file, and the id it was reached by.
  # Numbers in the line are the file's: a word's lexical id is hexadecimal, and the count of senses
  # it holds is written the same way.
  class Synset

    # The climb from this sense up its hypernym tree, which is a walk of its own rather than a
    # reading of the line it was built from.
    include HypernymPaths

    # The Leacock-Chodorow score, scaled by the depth of the part of speech's whole taxonomy.
    include LeacockChodorow

    # The name NLTK gives the sense, and the place in its index it is named by.
    include SynsetNames

    # The name of each part of speech by the letter a data file writes, among them the satellite
    # adjective, which is an adjective that names the adjective it hangs from.
    SYNSET_TYPE_TO_SYMBOL = { "n" => :noun, "v" => :verb, "a" => :adjective, "r" => :adverb,
                              "s" => :adjective_satallite }.freeze
    # The number WordNet writes a part of speech with in a sense key: the same letters as the data
    # files, numbered as the sense keys number them.
    SYNSET_TYPE_TO_NUMBER = { "n" => 1, "v" => 2, "a" => 3, "r" => 4, "s" => 5 }.freeze

    # The marker WordNet writes after a satellite adjective's lemma, which says where it stands
    # among the cluster it hangs from: (a), (p) or (ip).
    LEMMA_MARKER = /\((a|p|ip)\)\z/

    # A question and an array for each relation type, defined once here rather than on the class
    # for every synset built: #hypernyms? asks whether a synset has such a relation, #hypernyms
    # answers them.
    Relation::SYMBOL_TO_RELATION.each_key do |relation_type|

      define_method("#{relation_type}s?") do
        relations(relation_type).any?
      end

      define_method("#{relation_type}s") do
        relations(relation_type)
      end

    end

    # Builds a synset from a dictionary.
    #
    # @param [String] synset_id The id of the synset wanted.
    # @param [PureWordnetConnection] wordnet_connection The connection to read it through.
    # @param [Homographs, nil] homographs The homographs it was found under, or nil when it was
    #   reached by its id.
    # @param [Hash, nil] synset_hash The synset as the connection already read it, when it has
    #   been read, so that reaching a synset by its id reads its line once.
    # @param [String, nil] lemma The lemma the key it was reached by names, when it was reached by
    #   its sense key rather than by a word.
    def initialize(synset_id, wordnet_connection, homographs, synset_hash = nil, lemma: nil)

      @wordnet_connection = wordnet_connection
      @synset_hash = synset_hash || wordnet_connection.synset(synset_id)
      @homographs = homographs
      @lemma = lemma

    end

    # The part of speech the synset is written under, which a data file writes as one letter.
    #
    # @return [Symbol, nil] The part of speech, such as :noun, or nil for a letter the files have
    #   no name for.
    def synset_type

      SYNSET_TYPE_TO_SYMBOL[@synset_hash["synset_type"]]

    end

    # The letter the data file writes the synset's part of speech with, which tells a satellite
    # adjective from the head adjective it hangs from.
    #
    # @return [String] The letter, such as "n", "v", "a", "s" or "r".
    def part_of_speech_letter

      @synset_hash["synset_type"]

    end

    # The lemmas of the sense, in the order the data file writes them.
    #
    # @return [Array<String>] The lemmas.
    def words

      @words ||= map_from_words_with_lexical_ids(:word)

    end

    # The id the data file gives each lemma inside this sense, in hexadecimal, which a relation
    # between two words of their senses names them by.
    #
    # @return [Array<String>] The ids.
    def lexical_ids

      @lexical_ids ||= map_from_words_with_lexical_ids(:lexical_id)

    end

    # How many lemmas the sense holds, which is how many words mean it.
    #
    # @return [Integer] The number of lemmas.
    def size

      words.size

    end

    # Each lemma as the line writes it: the word, the id it holds inside the sense, and the marker
    # a satellite adjective carries.
    #
    # @return [Array<Hash>] One entry for each lemma, holding :word, :lexical_id and :marker.
    def words_with_lexical_ids

      @words_with_lexical_ids ||= @synset_hash["words"].split("|").map { |entry| lemma_entry(entry) }

    end

    # The marker the data file writes after each lemma, (a), (p) or (ip), or nil where it writes
    # none. A satellite adjective is marked so that a reader knows where it stands among the
    # cluster it hangs from, and the marker is not part of the word.
    #
    # @return [Array<String, nil>] One marker for each word, in the order of #words.
    def markers

      @markers ||= words_with_lexical_ids.map { |entry| entry[:marker] }

    end

    # The number of the lexicographer's file the sense belongs to, as the line writes it: what a
    # reader is told the sense is about, beyond its part of speech.
    #
    # @return [String] The number.
    def lexical_filenum

      @synset_hash["lexical_filenum"]

    end

    # The lexicographer's file the sense belongs to, as a name.
    #
    # @return [Symbol, nil] The name, such as :noun_animal, or nil for a number the files have no
    #   name for.
    def lexical_category

      lexical[:lex]

    end

    # The spelling this method had until 1.0, kept so a call written against it goes on working,
    # and answered with the line that says what it is called now.
    #
    # @return [Symbol, nil] The name of the lexicographer's file, as #lexical_category answers it.
    def lexical_catagory

      Deprecation.warn_once("lexical_catagory is spelled lexical_category, and will answer to " \
                            "that name alone in a later version")
      lexical_category

    end

    # What that file holds, as the files describe it: "nouns denoting animals", for one.
    #
    # @return [String, nil] The description.
    def lexical_description

      lexical[:description]

    end

    # The lexicographer's file the sense belongs to: its name and what it holds.
    #
    # @return [Hash, nil] The file, holding :lex and :description.
    def lexical

      LexicalCategory.for(lexical_filenum)

    end

    # The id the sense is known by: the letter of its part of speech and the byte offset it sits at
    # in the data file.
    #
    # @return [String] The id, such as "n02139199".
    def synset_id

      @synset_hash["synset_id"]

    end

    # The whole gloss the data file carries: the definition and, after it, any examples, in the
    # file's own punctuation.
    #
    # @return [String] The gloss of the synset.
    def gloss

      @synset_hash["gloss"]

    end

    # The definition a gloss begins with, without the examples that follow it. The data files put
    # the examples in double quotes after the definition, and they do not always put a separator
    # before the first of them, so the definition is read out of the gloss by the one reader of it
    # that the comparison against another reader uses too.
    #
    # @return [String] The definition of the synset.
    def definition

      @definition ||= Gloss.definition(gloss)

    end

    # The examples a gloss quotes after its definition. A quote holds one example, and the files
    # separate two of them with a semicolon or a comma, or with nothing at all.
    #
    # @return [Array<String>] The examples, or an empty array when the gloss quotes none.
    def examples

      @examples ||= gloss.to_s.scan(/"([^"]*)"/).flatten

    end

    # The sense keys of the synset, one for each lemma it holds, in the order the data file
    # writes the lemmas. A key is built from the line the synset is read from, the way WordNet
    # builds one: the lemma, the number of its part of speech, the lexicographer's file, the
    # lemma's own id, and, for a satellite adjective, the lemma that it hangs from. A dictionary
    # that ships no sense index answers none.
    #
    # @return [Array<String>] The sense keys, such as "mouse%1:05:00::".
    def sense_keys

      @sense_keys ||= if @wordnet_connection.ships_sense_index?
                        words_with_lexical_ids.filter_map { |lemma| sense_key_of(lemma) }
                      else
                        []
                      end

    end

    # The sense key of one lemma of the synset.
    #
    # @param [String] word The lemma wanted, in any case and with spaces for underscores.
    # @return [String, nil] The sense key, or nil when the synset holds no such lemma.
    def sense_key(word)

      position = words.index { |each| each.casecmp?(word.to_s) }
      position && sense_keys[position]

    end

    # The sentence frames a verb sense takes, by number, as its data line names them. A frame
    # belongs to the whole sense, or to one of its lemmas alone, and a lemma answers the frames of
    # the sense and its own, in the order the line writes them. The sentence each number stands for
    # is in WordNet's table of frames rather than in the dictionary's files.
    #
    # @param [String, nil] lemma The lemma wanted, in any case and with spaces for underscores, or
    #   nil for the frames the whole sense takes.
    # @return [Array<Integer>, nil] The frame numbers, or nil when the sense holds no such lemma.
    #   A sense that is not a verb takes no frames, with or without a lemma it holds.
    def frame_ids(lemma = nil)

      Frames.ids(self, line_frames, lemma)

    end

    # The sentence frames a verb sense takes, as WordNet writes them: the sentence each frame number
    # stands for, with `----s` left in place of the verb for a caller to inflect.
    #
    # @param [String, nil] lemma The lemma wanted, in any case and with spaces for underscores, or
    #   nil for the frames the whole sense takes.
    # @return [Array<String>, nil] The sentences, or nil when the sense holds no such lemma.
    #   A sense that is not a verb takes no frames, with or without a lemma it holds.
    def frames(lemma = nil)

      Frames.sentences(frame_ids(lemma))

    end

    # How often the senses of the synset were tagged in the semantic concordance: the counts of
    # every lemma it holds, added up. A word's own count is `Words::Homographs#frequency`, which
    # asks for one lemma rather than the whole synset.
    #
    # @return [Integer, nil] The count, or nil when the concordance never tagged any sense of it,
    #   which is also what a dictionary that ships no sense index answers. A count of zero is no
    #   count, so it is never answered as one.
    def frequency

      return @frequency if defined?(@frequency)

      @frequency = @wordnet_connection.frequency(synset_id)

    end

    # The base form this sense was found under, in the part of speech the sense belongs to: a word
    # can come from a different base form in one part of speech than in another. A sense reached by
    # its sense key answers the lemma that key names, which is the one it was reached by.
    #
    # @return [String, nil] The base form, or nil when the sense was reached by its id.
    def lemma

      return @lemma unless @lemma.nil?
      return nil if @homographs.nil?

      @lemma = @homographs.lemma(synset_id[0])

    end

    attr_reader :homographs

    # What a program reading the sense is shown: what the dictionary answered, before it was read
    # into this object.
    #
    # @return [String] The sense as the data line wrote it.
    def inspect

      @synset_hash.inspect

    end

    # The relations the sense has to other senses, as the data file writes them: hypernyms,
    # hyponyms, antonyms and the rest.
    #
    # @param [Symbol, String] type One relation type, by its name (:hypernym) or by the symbol the
    #   data files write it with ("@"), or :all for every one of them.
    # @return [Array<Relation>] The relations.
    def relations(type = :all)

      wanted = wanted_relation_type(type)
      wanted.nil? ? all_relations : all_relations.select { |relation| relation.relation_type == wanted }

    end

    # The senses this one evokes, and how strongly, from Princeton's evocation release, which is
    # fetched rather than shipped: `words data install evocation`. Without it this answers nil and
    # says once what to fetch; a sense the release did not rate answers nil and says nothing. Each
    # entry answers the sense it points at as a `Synset`, which is what makes
    # `sense.evocations[20][:destination].words` work as it did in 0.4.6.
    #
    # @return [Evocations, nil]
    def evocations

      Evocations.of(self, @wordnet_connection)

    end

    # The sense as a reader asks for it in a sentence: its words, and what it means.
    #
    # @return [String] The line.
    def to_s

      @to_s ||= "#{synset_type.to_s.capitalize} including word(s): #{words.map do |word|
        "\"#{word}\""
      end.join(', ')} meaning: #{gloss}"

    end

    alias word lemma

    private

    # One lemma's sense key, in the shape the data line holds it: the lemma as the file spells it,
    # the part of speech's number, the lexicographer's file, and the lemma's own id, which the file
    # writes in hexadecimal. A satellite adjective's key names the adjective it hangs from. A
    # synset whose line names a part of speech the files do not have answers no key, since the
    # number its key would carry is the one the letter stands for.
    def sense_key_of(lemma)

      type = SYNSET_TYPE_TO_NUMBER[@synset_hash["synset_type"]]
      return nil if type.nil?

      format("%<lemma>s%%%<type>d:%<file>02d:%<id>02d:%<head>s:%<head_id>s",
             **key_fields(lemma, type)).downcase

    end

    # The parts of a sense key, by name, among them the lemma a satellite adjective hangs from.
    def key_fields(lemma, type)

      head = head_lemma

      { lemma: lemma[:word].tr(" ", "_"), type: type, file: lexical_filenum.to_i,
        id: lemma[:lexical_id].to_i(16), head: head ? head[:word].tr(" ", "_") : "",
        head_id: head ? format("%02d", head[:lexical_id].to_i(16)) : "" }

    end

    # The first lemma of the adjective a satellite adjective is similar to, which its key names,
    # or nil for a synset of another part of speech or one that hangs from nothing.
    def head_lemma

      return nil unless @synset_hash["synset_type"] == "s"
      return @head_lemma if defined?(@head_lemma)

      @head_lemma = relations(:similar_to).first&.destination&.words_with_lexical_ids&.first

    end

    def all_relations

      @all_relations ||= @synset_hash["relations"].to_s.split("|").map do |relation|
        Relation.new(relation, self, @wordnet_connection)
      end

    end

    # The relation type a caller asked for, by its name or by the symbol the data files write. A
    # type the dictionary has no name for asks for every relation.
    def wanted_relation_type(type)

      if Relation::SYMBOL_TO_RELATION.include?(type.to_sym)
        type.to_sym
      elsif Relation::RELATION_TO_SYMBOL.include?(type.to_s)
        Relation::RELATION_TO_SYMBOL[type.to_s]
      end

    end

    # The frames the data line names, as the number of each and the place of the lemma it belongs
    # to, read from the dictionary the first time a frame is asked for.
    def line_frames

      @line_frames ||= @wordnet_connection.frames(synset_id) || []

    end

    def map_from_words_with_lexical_ids(value)

      words_with_lexical_ids.map { |word_with_num| word_with_num[value] }

    end

    # One lemma as the data file writes it: the lemma, the lexical id that follows it, and the
    # marker a satellite adjective carries. Only the last dot separates a lemma from its id, since
    # a lemma may hold a dot of its own: "a.m.", "d.o.a." and "H. pylori" are cut at every dot,
    # which read the last of them as the letter "H".
    def lemma_entry(entry)

      word, _, lexical_id = entry.rpartition(".")
      word, marker = split_marker(word)
      { word: word.tr("_", " "), lexical_id: lexical_id, marker: marker }

    end

    # A lemma and the marker WordNet writes after it, which is one of (a), (p) or (ip).
    def split_marker(word)

      marker = word[LEMMA_MARKER, 1]
      marker.nil? ? [word, nil] : [word[0...-(marker.length + 2)], marker]

    end

  end

end
