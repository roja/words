# frozen_string_literal: true

RSpec.describe Words::Morphology do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }

  # A dictionary directory carrying the exception lines given, beside the fixture's data files.
  def dictionary_with(extra: {})
    Dir.mktmpdir("words-morphology").tap do |dir|
      FileUtils.cp_r("#{fixture}/.", dir)
      extra.each { |name, lines| File.write(File.join(dir, "#{name}.exc"), lines.join) }
      (@temporary ||= []) << dir
    end
  end

  after { Array(@temporary).each { |dir| FileUtils.remove_entry(dir) } }

  describe "the rules of detachment" do
    let(:morphology) { described_class.new(dictionary_with) }

    it "detaches a plural noun ending in s" do
      expect(morphology.base_forms("animals", "noun")).to eq ["animal"]
    end

    # A rule that matches a word makes a base form of it, and the rules are taken in the order
    # WordNet writes them, so a noun in -ses answers -se before -s: the dictionary then decides
    # which of them is a word.
    it "detaches the plural of a noun in -s, -ses, -xes, -zes, -ches and -shes" do
      expect(morphology.base_forms("buses", "noun")).to eq %w[buse bus]
      expect(morphology.base_forms("boxes", "noun")).to eq %w[boxe box]
      expect(morphology.base_forms("waltzes", "noun")).to eq %w[waltze waltz]
      expect(morphology.base_forms("churches", "noun")).to eq %w[churche church]
      expect(morphology.base_forms("dishes", "noun")).to eq %w[dishe dish]
    end

    it "detaches a plural noun ending in -men and -ies" do
      expect(morphology.base_forms("workmen", "noun")).to eq ["workman"]
      expect(morphology.base_forms("batteries", "noun")).to eq %w[batterie battery]
    end

    it "detaches a verb ending in s, ies, es, ed and ing" do
      expect(morphology.base_forms("runs", "verb")).to eq ["run"]
      expect(morphology.base_forms("hurries", "verb")).to eq %w[hurrie hurry hurri]
      expect(morphology.base_forms("frees", "verb")).to eq %w[free fre]
      expect(morphology.base_forms("freed", "verb")).to eq %w[free fre]
      expect(morphology.base_forms("freeing", "verb")).to eq %w[freee free]
    end

    it "detaches a comparative and a superlative adjective" do
      expect(morphology.base_forms("slower", "adj")).to eq %w[slow slowe]
      expect(morphology.base_forms("slowest", "adj")).to eq %w[slow slowe]
    end

    it "detaches nothing from an adverb" do
      expect(morphology.base_forms("quickly", "adv")).to eq []
    end

    it "leaves a word with no ending to detach alone" do
      expect(morphology.base_forms("mouse", "noun")).to eq []
    end

    it "takes the base forms of every part of speech when none is named" do
      expect(morphology.base_forms("beats")).to eq %w[beat]
    end
  end

  describe "the exception lists" do
    it "answers a form its list holds, and does not go on to the rules" do
      morphology = described_class.new(dictionary_with(extra: { "noun" => ["mice mouse\n"] }))

      expect(morphology.base_forms("mice", "noun")).to eq ["mouse"]
      expect(morphology.listed?("mice", "noun")).to be true
    end

    it "answers every base form a line holds" do
      morphology = described_class.new(dictionary_with(extra: { "adj" => ["better good well\n"] }))

      expect(morphology.base_forms("better", "adj")).to eq %w[good well]
    end

    it "holds no form when the dictionary ships no list" do
      morphology = described_class.new(dictionary_with)

      expect(morphology.exceptions.values).to all(be_empty)
      expect(morphology.listed?("mice", "noun")).to be false
    end

    # A form is read however it is written: a capital is no different from a small letter, and a
    # symbol is read as its name.
    it "reads a form however it is written" do
      morphology = described_class.new(dictionary_with(extra: { "noun" => ["mice mouse\n"] }))

      expect(morphology.base_forms("Mice", "noun")).to eq ["mouse"]
      expect(morphology.base_forms("MICE")).to eq ["mouse"]
      expect(morphology.base_forms(:mice, "noun")).to eq ["mouse"]
    end

    # The list a dictionary ships is the dictionary's: what a caller does with the answer to one
    # ask does not change what the next ask answers.
    it "answers a copy of a listed form, which a caller cannot change" do
      morphology = described_class.new(dictionary_with(extra: { "noun" => ["mice mouse\n"] }))
      forms = morphology.base_forms("mice", "noun")
      forms << "mouses"

      expect(morphology.base_forms("mice", "noun")).to eq ["mouse"]
    end

    # A part of speech the dictionary holds no list for answers nothing rather than raising.
    it "answers nothing for a part of speech it holds no list for" do
      morphology = described_class.new(dictionary_with)

      expect(morphology.base_forms("mice", :pronoun)).to eq []
    end
  end

  describe "the order the parts of speech are tried in" do
    let(:morphology) { described_class.new(dictionary_with(extra: { "verb" => ["was be\n"] })) }

    # The list of exceptions is the dictionary's own answer about a form; the rules are a guess
    # from its ending. Where both answer, in different parts of speech, the dictionary's answer
    # is preferred, so "was" is the past of "be" before it is a plural of "wa".
    it "answers a form an exception list names before one the rules make" do
      expect(morphology.base_forms_with_pos("was")).to start_with %w[be verb]
    end

    # Where only the rules answer, the longer ending is the more specific reading of the form:
    # "does" is the third person of "do", whose ending is -es, before it is a plural of "doe".
    it "answers a longer ending before a shorter one" do
      pairs = morphology.base_forms_with_pos("does")

      expect(pairs.index(%w[do verb])).to be < pairs.index(%w[doe noun])
    end

    it "names the part of speech each base form was found for" do
      pairs = morphology.base_forms_with_pos("dogs")

      expect(pairs.map(&:size).uniq).to eq [2]
      expect(pairs.map(&:last)).to all(be_in(%w[noun verb adj adv]))
    end
  end

  describe "a lookup that reaches a base form" do
    let(:words) { Words::Wordnet.new(:pure, dictionary_with(extra: { "noun" => ["mice mouse\n"] })) }

    after { words.close! }

    it "finds a word through the rule for a plural" do
      expect(words.find("animals").lemma).to eq "animal"
      expect(words.find("animals").synset_ids).to eq words.find("animal").noun_ids
    end

    it "finds a word through an exception list the dictionary ships" do
      expect(words.find("mice").lemma).to eq "mouse"
      expect(words.find("mice").synset_ids).to eq words.find("mouse").noun_ids
    end

    it "prefers a lemma the dictionary holds to a base form of it" do
      expect(words.find("mouse").lemma).to eq "mouse"
    end

    it "still finds nothing for a word that is not there" do
      expect(words.find("notaword")).to be_nil
      expect(words.find("notawords")).to be_nil
    end

    it "lemmatizes a word to the base form the dictionary holds" do
      expect(words.lemmatize("animals")).to eq "animal"
      expect(words.lemmatize("mice")).to eq "mouse"
    end

    it "lemmatizes a word that is already a base form to itself" do
      expect(words.lemmatize("animal")).to eq "animal"
    end

    it "lemmatizes a word the dictionary does not hold to nil" do
      expect(words.lemmatize("notaword")).to be_nil
    end

    # A base form can be more than one part of speech, and an inflection of it belongs to every
    # one of them: "dogs" is both the plural of the noun and the third person of the verb, so a
    # lookup answers in both, as WordNet's own reader does.
    it "answers in every part of speech the inflection can be read in" do
      expect(words.find("dogs").available_pos).to eq %i[noun verb]
      expect(words.find("dog").available_pos).to eq %i[noun verb]
      expect(words.lemmatize("dogs")).to eq "dog"
    end

    it "answers in the part of speech the exception list names" do
      dictionary = dictionary_with(extra: { "verb" => ["dogged dog\n"] })
      verb_words = Words::Wordnet.new(:pure, dictionary)

      begin
        expect(verb_words.find("dogged").available_pos).to eq [:verb]
        expect(verb_words.find("dogged").lemma).to eq "dog"
      ensure
        verb_words.close!
      end
    end
  end
end
