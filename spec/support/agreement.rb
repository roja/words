# frozen_string_literal: true

require "json"

# Compares what the gem answers with what an outside reader answered, for one edition: the golden
# files hold NLTK 3.10.4's `WordNetCorpusReader` answers over the same dictionary files, and the
# golden names every sense the way the index files name it.
module Agreement
  # The pointer types the reader files against a lemma rather than a synset: it shows only
  # synset-level pointers when asked about a synset.
  WORD_TO_WORD = %w[antonym derivationally_related_form pertainym see_also
                    domain_of_synset_topic domain_of_synset_region domain_of_synset_usage
                    member_of_this_domain_topic member_of_this_domain_region
                    member_of_this_domain_usage].freeze

  # A pointer neither reader can put in the same shape, and so the one left out of the comparison.
  SKIPPED_TYPES = %w[participle_of_verb].freeze

  # The name this version gives each edition, as the golden files name them.
  EDITION_NAMES = { "princeton-3.0" => :princeton_30, "oewn-2025" => :oewn_2025 }.freeze

  module_function

  # Every term of a golden file whose answer differs, each as one line naming the term and the
  # attributes that differ.
  def disagreements(words, golden)
    golden.fetch("terms").filter_map do |term, expected|
      out = AgreementDetails.differences(expected, answer_from(words, term))
      "#{term.inspect}: #{out.join('; ')}" unless out.empty?
    end
  end

  # The gem's answer for one term, in the shape the golden keeps. A sense whose climb to a root the
  # gem refuses, because the hypernym pointers of the dictionary hold a cycle, is answered without
  # its paths and depths and named in the answer's own `not_compared`.
  def answer_from(words, term)
    homographs = words.find(term)
    return { "absent" => true, "senses" => [] } if homographs.nil?

    refused = []
    senses = homographs.synsets.map { |synset| sense_of(synset, refused) }
    answer = { "absent" => false, "senses" => senses.sort_by { |sense| sense["id"] } }
    answer["not_compared"] = refused.sort unless refused.empty?
    answer
  end

  # One sense as the golden keeps it.
  def sense_of(synset, refused = [])
    sense = { "id" => synset.synset_id,
              "lemmas" => synset.words,
              "definition" => synset.definition,
              "examples" => synset.examples,
              "sense_keys" => synset.sense_keys,
              "relations" => relations_of(synset) }
    sense.merge!(walks_of(synset, refused))
  end

  # A sense's climb to the roots of its tree, as the reader answers it: every path as the ids it
  # steps through, and the fewest and the most steps from a root down. A sense inside a cycle of
  # hypernym pointers hangs from no root and the climb refuses it, so it is answered without them.
  def walks_of(synset, refused = [])
    paths = synset.hypernym_paths.map { |path| path.map(&:synset_id) }
    { "hypernym_paths" => paths.sort_by(&:inspect),
      "min_depth" => synset.min_depth,
      "max_depth" => synset.max_depth }
  rescue BadWordnetDataset
    refused << synset.synset_id
    {}
  end

  # A synset's relations as "type:::destination", by type and destination only: the two readers
  # attribute a word-to-word pointer to different words, so the pairs of synsets are compared.
  def relations_of(synset)
    found = Hash.new { |hash, key| hash[key] = [] }
    synset.relations.each { |relation| keep(found, relation) }
    found.transform_values { |entries| entries.uniq.sort }
  end

  def keep(found, relation)
    return if skipped?(relation)

    type = relation.relation_type.to_s
    found[type] << "#{type}:::#{relation.destination.synset_id}"
  end

  # Whether a pointer is one this comparison leaves out, and so is not measured by it.
  def skipped?(relation)
    type = relation.relation_type.to_s
    SKIPPED_TYPES.include?(type) || (!WORD_TO_WORD.include?(type) && !relation.is_semantic?)
  end
end

# What differs between the reader's answer for a term and the gem's, attribute by attribute.
module AgreementDetails
  # The escapes Open English WordNet writes where a sense key cannot hold the character: its file
  # spells the lemma "3-D" as "3--d", and the key of that lemma reads "3-d".
  KEY_ESCAPES = { "-apos-" => "'", "-sol-" => "/", "-plus-" => "+" }.freeze

  module_function

  # What the gem answered that the reader did not, for one term, as a list of lines.
  def differences(expected, found)
    return absence_difference(expected, found) if expected["absent"] || found["absent"]

    wanted = senses_of(expected).map { |sense| sense["id"] }
    got = senses_of(found).map { |sense| sense["id"] }
    out = wanted.sort == got.sort ? [] : ["senses: expected #{wanted.inspect}, found #{got.inspect}"]
    out.concat(sense_differences(expected, found))
    out
  end

  def absence_difference(expected, found)
    return [] if expected["absent"] && found["absent"]
    return ["answered, the reader answers nothing"] if expected["absent"]

    ["nothing, the reader answers #{expected['senses'].length} sense(s)"]
  end

  # The distinct senses of an answer. A reader lists a synset once for each lemma of the term it
  # holds, so Open English WordNet's sense of "a", which holds both "A" and "a", arrives twice; one
  # synset is one sense.
  def senses_of(answer)
    answer["senses"].uniq { |sense| sense["id"] }
  end

  # The differences of each sense both readers hold, in the reader's order. A sense whose climb to
  # a root is refused for a cycle carries no paths and no depths in either answer, and each answer
  # names it in its own `not_compared`: the two are alike, and a reader that answered a walk for a
  # sense the gem refuses would show as a disagreement about its paths.
  def sense_differences(expected, found)
    by_id = senses_of(found).to_h { |sense| [sense["id"], sense] }
    senses_of(expected).flat_map do |sense|
      other = by_id[sense["id"]]
      other.nil? ? [] : attribute_differences(sense, other)
    end
  end

  # The attributes of one sense that differ.
  def attribute_differences(sense, other)
    lemma_differences(sense, other) + definition_differences(sense, other) +
      example_differences(sense, other) + sense_key_differences(sense, other) +
      relation_differences(sense, other) + walk_differences(sense, other)
  end

  # The climb from a sense to the roots of its tree, which both readers answer as a set of paths:
  # the reader lists the paths in the order its own walk finds them, so the order is not compared,
  # only the paths themselves. The fewest and the most steps down from a root are each one number.
  def walk_differences(sense, other)
    path_differences(sense, other) + depth_differences(sense, other, "min_depth") +
      depth_differences(sense, other, "max_depth")
  end

  def path_differences(sense, other)
    wanted = sense["hypernym_paths"]
    found = other["hypernym_paths"]
    return [] if wanted.nil? && found.nil?
    return [] if Array(wanted).sort == Array(found).sort

    ["#{sense['id']} hypernym_paths: expected #{Array(wanted).sort.inspect}, found #{Array(found).sort.inspect}"]
  end

  def depth_differences(sense, other, attribute)
    wanted = sense[attribute]
    found = other[attribute]
    return [] if wanted == found

    ["#{sense['id']} #{attribute}: expected #{wanted.inspect}, found #{found.inspect}"]
  end

  # A lemma as the gem presents it: the files spell a lemma with underscores for its spaces, and a
  # satellite adjective carries the marker (a), (p) or (ip), which the gem leaves off.
  def lemma_names(lemmas)
    Array(lemmas).map { |lemma| lemma.to_s.tr("_", " ").sub(/\((a|p|ip)\)\z/, "") }
  end

  def lemma_differences(sense, other)
    wanted = lemma_names(sense["lemmas"])
    return [] if wanted == lemma_names(other["lemmas"])

    ["#{sense['id']} lemmas: expected #{wanted.inspect}, found #{lemma_names(other['lemmas']).inspect}"]
  end

  # The definition a gloss begins with. The reader takes the quoted examples out of the gloss and
  # leaves the separators behind, so both sides are cut at the first semicolon before comparing;
  # the examples themselves are compared in full.
  def definition_of(sense)
    (sense["definition"] || sense["gloss"]).to_s.split(";").first.to_s.strip
  end

  def definition_differences(sense, other)
    return [] if definition_of(sense) == definition_of(other)

    ["#{sense['id']} definition: expected #{definition_of(sense).inspect}, found #{definition_of(other).inspect}"]
  end

  def example_differences(sense, other)
    wanted = Array(sense["examples"])
    return [] if wanted == Array(other["examples"])

    ["#{sense['id']} examples: expected #{wanted.inspect}, found #{Array(other['examples']).inspect}"]
  end

  # A sense key with the escapes read back and a run of hyphens taken as one, so that the two
  # spellings of a lemma inside a key are the same key.
  def comparable_key(key)
    lemma, rest = key.to_s.split("%", 2)
    text = lemma.to_s
    KEY_ESCAPES.each { |escape, character| text = text.gsub(escape, character) }
    [text.gsub(/-+/, "-"), rest].compact.join("%")
  end

  def sense_key_differences(sense, other)
    wanted = Array(sense["sense_keys"]).map { |key| comparable_key(key) }
    found = Array(other["sense_keys"]).map { |key| comparable_key(key) }
    return [] if wanted == found

    ["#{sense['id']} sense keys: expected #{wanted.inspect}, found #{found.inspect}"]
  end

  # The relations of one sense that differ, by type.
  def relation_differences(sense, other)
    wanted = sense["relations"] || {}
    got = other["relations"] || {}
    (wanted.keys | got.keys).filter_map do |type|
      next if wanted.fetch(type, []) == got.fetch(type, [])

      "#{sense['id']} #{type}: expected #{wanted.fetch(type, []).inspect}, found #{got.fetch(type, []).inspect}"
    end
  end
end
