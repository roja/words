# frozen_string_literal: true

module Words

  # The lexicographer's files a WordNet sense can belong to, in the order a data file numbers them:
  # the number a synset's line carries names one of these, which says what the file holds.
  module LexicalCategory

    # The name of each file by its number, and what it holds.
    CATEGORIES = [{ lex: :adj_all, description: "all adjective clusters" },
                  { lex: :adj_pert, description: "relational adjectives (pertainyms)" },
                  { lex: :adv_all, description: "all adverbs" },
                  { lex: :noun_Tops, description: "unique beginner for nouns" },
                  { lex: :noun_act, description: "nouns denoting acts or actions" },
                  { lex: :noun_animal, description: "nouns denoting animals" },
                  { lex: :noun_artifact, description: "nouns denoting man-made objects" },
                  { lex: :noun_attribute, description: "nouns denoting attributes of people and objects" },
                  { lex: :noun_body, description: "nouns denoting body parts" },
                  { lex: :noun_cognition, description: "nouns denoting cognitive processes and contents" },
                  { lex: :noun_communication,
                    description: "nouns denoting communicative processes and contents" },
                  { lex: :noun_event, description: "nouns denoting natural events" },
                  { lex: :noun_feeling, description: "nouns denoting feelings and emotions" },
                  { lex: :noun_food, description: "nouns denoting foods and drinks" },
                  { lex: :noun_group, description: "nouns denoting groupings of people or objects" },
                  { lex: :noun_location, description: "nouns denoting spatial position" },
                  { lex: :noun_motive, description: "nouns denoting goals" },
                  { lex: :noun_object, description: "nouns denoting natural objects (not man-made)" },
                  { lex: :noun_person, description: "nouns denoting people" },
                  { lex: :noun_phenomenon, description: "nouns denoting natural phenomena" },
                  { lex: :noun_plant, description: "nouns denoting plants" },
                  { lex: :noun_possession, description: "nouns denoting possession and transfer of possession" },
                  { lex: :noun_process, description: "nouns denoting natural processes" },
                  { lex: :noun_quantity, description: "nouns denoting quantities and units of measure" },
                  { lex: :noun_relation,
                    description: "nouns denoting relations between people or things or ideas" },
                  { lex: :noun_shape, description: "nouns denoting two and three dimensional shapes" },
                  { lex: :noun_state, description: "nouns denoting stable states of affairs" },
                  { lex: :noun_substance, description: "nouns denoting substances" },
                  { lex: :noun_time, description: "nouns denoting time and temporal relations" },
                  { lex: :verb_body, description: "verbs of grooming, dressing and bodily care" },
                  { lex: :verb_change, description: "verbs of size, temperature change, intensifying, etc." },
                  { lex: :verb_cognition, description: "verbs of thinking, judging, analyzing, doubting" },
                  { lex: :verb_communication, description: "verbs of telling, asking, ordering, singing" },
                  { lex: :verb_competition, description: "verbs of fighting, athletic activities" },
                  { lex: :verb_consumption, description: "verbs of eating and drinking" },
                  { lex: :verb_contact, description: "verbs of touching, hitting, tying, digging" },
                  { lex: :verb_creation, description: "verbs of sewing, baking, painting, performing" },
                  { lex: :verb_emotion, description: "verbs of feeling" },
                  { lex: :verb_motion, description: "verbs of walking, flying, swimming" },
                  { lex: :verb_perception, description: "verbs of seeing, hearing, feeling" },
                  { lex: :verb_possession, description: "verbs of buying, selling, owning" },
                  { lex: :verb_social, description: "verbs of political and social activities and events" },
                  { lex: :verb_stative, description: "verbs of being, having, spatial relations" },
                  { lex: :verb_weather, description: "verbs of raining, snowing, thawing, thundering" },
                  { lex: :adj_ppl, description: "participial adjectives" }].freeze

    class << self

      # The lexicographer's file a sense belongs to.
      #
      # @param [String, Integer] number The number a synset's line carries.
      # @return [Hash, nil] The file's name and what it holds, or nil for a number it has none for.
      def for(number)

        CATEGORIES[number.to_i]

      end

    end

  end

end
