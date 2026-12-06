# coding: utf-8

# local includes
require File.join(File.dirname(__FILE__), 'relation.rb')

module Words

  class Synset

    SYNSET_TYPE_TO_SYMBOL = {"n" => :noun, "v" => :verb, "a" => :adjective, "r" => :adverb, "s" => :adjective_satallite }
    SYNSET_TYPE_TO_NUMBER = { "n" => 1, "v" => 2, "a" => 3, "r" => 4, "s" => 5 }

    # The marker WordNet writes after a satellite adjective's lemma, which says where it stands
    # among the cluster it hangs from: (a), (p) or (ip).
    LEMMA_MARKER = /\((a|p|ip)\)\z/

    NUM_TO_LEX = [{ :lex => :adj_all, :description => "all adjective clusters" },
                  { :lex => :adj_pert, :description => "relational adjectives (pertainyms)" },
                  { :lex => :adv_all, :description => "all adverbs" },
                  { :lex => :noun_Tops, :description => "unique beginner for nouns" },
                  { :lex => :noun_act, :description => "nouns denoting acts or actions" },
                  { :lex => :noun_animal, :description => "nouns denoting animals" },
                  { :lex => :noun_artifact, :description => "nouns denoting man-made objects" },
                  { :lex => :noun_attribute, :description => "nouns denoting attributes of people and objects" },
                  { :lex => :noun_body, :description => "nouns denoting body parts" },
                  { :lex => :noun_cognition, :description => "nouns denoting cognitive processes and contents" },
                  { :lex => :noun_communication, :description => "nouns denoting communicative processes and contents" },
                  { :lex => :noun_event, :description => "nouns denoting natural events" },
                  { :lex => :noun_feeling, :description => "nouns denoting feelings and emotions" },
                  { :lex => :noun_food, :description => "nouns denoting foods and drinks" },
                  { :lex => :noun_group, :description => "nouns denoting groupings of people or objects" },
                  { :lex => :noun_location, :description => "nouns denoting spatial position" },
                  { :lex => :noun_motive, :description => "nouns denoting goals" },
                  { :lex => :noun_object, :description => "nouns denoting natural objects (not man-made)" },
                  { :lex => :noun_person, :description => "nouns denoting people" },
                  { :lex => :noun_phenomenon, :description => "nouns denoting natural phenomena" },
                  { :lex => :noun_plant, :description => "nouns denoting plants" },
                  { :lex => :noun_possession, :description => "nouns denoting possession and transfer of possession" },
                  { :lex => :noun_process, :description => "nouns denoting natural processes" },
                  { :lex => :noun_quantity, :description => "nouns denoting quantities and units of measure" },
                  { :lex => :noun_relation, :description => "nouns denoting relations between people or things or ideas" },
                  { :lex => :noun_shape, :description => "nouns denoting two and three dimensional shapes" },
                  { :lex => :noun_state, :description => "nouns denoting stable states of affairs" },
                  { :lex => :noun_substance, :description => "nouns denoting substances" },
                  { :lex => :noun_time, :description => "nouns denoting time and temporal relations" },
                  { :lex => :verb_body, :description => "verbs of grooming, dressing and bodily care" },
                  { :lex => :verb_change, :description => "verbs of size, temperature change, intensifying, etc." },
                  { :lex => :verb_cognition, :description => "verbs of thinking, judging, analyzing, doubting" },
                  { :lex => :verb_communication, :description => "verbs of telling, asking, ordering, singing" },
                  { :lex => :verb_competition, :description => "verbs of fighting, athletic activities" },
                  { :lex => :verb_consumption, :description => "verbs of eating and drinking" },
                  { :lex => :verb_contact, :description => "verbs of touching, hitting, tying, digging" },
                  { :lex => :verb_creation, :description => "verbs of sewing, baking, painting, performing" },
                  { :lex => :verb_emotion, :description => "verbs of feeling" },
                  { :lex => :verb_motion, :description => "verbs of walking, flying, swimming" },
                  { :lex => :verb_perception, :description => "verbs of seeing, hearing, feeling" },
                  { :lex => :verb_possession, :description => "verbs of buying, selling, owning" },
                  { :lex => :verb_social, :description => "verbs of political and social activities and events" },
                  { :lex => :verb_stative, :description => "verbs of being, having, spatial relations" },
                  { :lex => :verb_weather, :description => "verbs of raining, snowing, thawing, thundering" },
                  { :lex => :adj_ppl, :description => "participial adjectives" }]

    # A question and an array for each relation type, defined once here rather than on the class
    # for every synset built: #hypernyms? asks whether a synset has such a relation, #hypernyms
    # answers them.
    Relation::SYMBOL_TO_RELATION.keys.each do |relation_type|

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
    def initialize(synset_id, wordnet_connection, homographs, synset_hash = nil)

      @wordnet_connection = wordnet_connection
        @synset_hash = synset_hash || wordnet_connection.synset(synset_id)
        @homographs = homographs

    end

    def synset_type

      SYNSET_TYPE_TO_SYMBOL[@synset_hash["synset_type"]]

    end

    def words

      @words ||= map_from_words_with_lexical_ids(:word)

    end

    def lexical_ids

      @lexical_ids ||= map_from_words_with_lexical_ids(:lexical_id)

    end

    def size

      words.size

    end

    def words_with_lexical_ids

      @words_with_num ||= @synset_hash["words"].split('|').map { |entry| lemma_entry(entry) }

    end

    # The marker the data file writes after each lemma, (a), (p) or (ip), or nil where it writes
    # none. A satellite adjective is marked so that a reader knows where it stands among the
    # cluster it hangs from, and the marker is not part of the word.
    #
    # @return [Array<String, nil>] One marker for each word, in the order of #words.
    def markers

      @markers ||= words_with_lexical_ids.map { |entry| entry[:marker] }

    end

    def lexical_filenum

      @synset_hash["lexical_filenum"]

    end

    def lexical_category

      lexical[:lex]

    end
    # The spelling this method had until 1.0, kept so a call written against it goes on working.
    alias lexical_catagory lexical_category

    def lexical_description

      lexical[:description]

    end

    def lexical

      NUM_TO_LEX[lexical_filenum.to_i]

    end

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

    # The definition a gloss begins with, without the examples that may follow it. The data files
    # put the examples in double quotes after the definition, and they do not always put a
    # separator before the first of them, so the definition is what comes before the first quote,
    # less the punctuation that held it.
    #
    # @return [String] The definition of the synset.
    def definition

      @definition ||= gloss.to_s.split('"').first.to_s.sub(/[;,\s]+\z/, "")

    end

    # The examples a gloss quotes after its definition. A quote holds one example, and the files
    # separate two of them with a semicolon or a comma, or with nothing at all.
    #
    # @return [Array<String>] The examples, or an empty array when the gloss quotes none.
    def examples

      @examples ||= gloss.to_s.scan(/"([^"]*)"/).flatten

    end

    # The sense keys of the synset, one for each lemma it holds, in the order the data file
    # writes the lemmas. A dictionary that ships no sense index answers none.
    #
    # @return [Array<String>] The sense keys, such as "mouse%1:05:00::".
    def sense_keys

      keys = keys_for_words
      @sense_keys ||= keys.compact

    end

    # The sense key of one lemma of the synset.
    #
    # @param [String] word The lemma wanted, in any case and with spaces for underscores.
    # @return [String, nil] The sense key, or nil when the synset holds no such lemma.
    def sense_key(word)

      position = words.index { |each| each.casecmp?(word.to_s) }
      position && keys_for_words[position]

    end

    # How often the senses of the synset were tagged in the semantic concordance: the counts of
    # every lemma it holds, added up. A word's own count is `Words::Homographs#frequency`, which
    # asks for one lemma rather than the whole synset. A dictionary that ships no sense index
    # answers zero.
    #
    # @return [Integer] The count.
    def frequency

      @frequency ||= @wordnet_connection.frequency(synset_id)

    end

    # The base form this sense was found under, in the part of speech the sense belongs to: a word
    # can come from a different base form in one part of speech than in another.
    #
    # @return [String] The base form, or nil when the sense was reached by its id.
    def lemma

      @homographs.lemma(synset_id[0])

    end

    def homographs

      @homographs

    end

    def inspect

      @synset_hash.inspect

    end

    def relations(type = :all)

      @relations ||= @synset_hash["relations"].split('|').map { |relation| Relation.new(relation, self, @wordnet_connection) }

        case
        when Relation::SYMBOL_TO_RELATION.include?(type.to_sym)
          @relations.select { |relation| relation.relation_type == type.to_sym }
        when Relation::RELATION_TO_SYMBOL.include?(type.to_s)
          @relations.select { |relation| relation.relation_type == Relation::RELATION_TO_SYMBOL[type.to_s] }
        else
          @relations
        end

    end

    # The evocations of a sense, which this version does not build. WordNet's own evocation dataset
    # was a WordNet 2.x extra that the project stopped publishing, so a dictionary here never
    # carried one, and this answered nil whenever it was called. It answers nil still, so a
    # program that guards its use of them goes on running, and says once what to read instead.
    #
    # @return [nil] Nothing, as before.
    def evocations

      Deprecation.warn_once(no_evocations_message)

      nil

    end

    def to_s

      @to_s ||= "#{synset_type.to_s.capitalize} including word(s): #{words.map { |word| '"' + word + '"' }.join(', ')} meaning: #{gloss}"

    end

    alias word lemma

  private

    # What is said the first time a program asks a sense for its evocations: that they are not
    # built here, and what a dictionary does publish about a sense's company.
    def no_evocations_message

      "sense evocations are no longer built, and #evocations answers nil; a dictionary's own " \
        "relations are read with #relations, #derivationally_related_forms and #antonyms"

    end

    # The sense key of each lemma of the synset, in the order the data file writes them, with nil
    # where the dictionary's sense index names none for a lemma.
    def keys_for_words

      @keys_for_words ||= @wordnet_connection.sense_keys(synset_id, words)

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
      { :word => word.gsub('_', ' '), :lexical_id => lexical_id, :marker => marker }

    end

    # A lemma and the marker WordNet writes after it, which is one of (a), (p) or (ip).
    def split_marker(word)

      marker = word[LEMMA_MARKER, 1]
      marker.nil? ? [word, nil] : [word[0...-(marker.length + 2)], marker]

    end

  end

end
