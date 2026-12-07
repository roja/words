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

  # The same, with index lines added to the fixture's own and the file left sorted by lemma, which
  # is the order the reader finds an entry in.
  def dictionary_indexing(lines, pos: "noun")
    dictionary_with.tap do |dir|
      path = File.join(dir, "index.#{pos}")
      notice, body = File.readlines(path).partition { |line| line =~ /\A\s+\d+ / }
      File.write(path, (notice + (body + lines).sort_by { |line| line[/\A\S+/] }).join)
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

    # A list line the build wrote without a base form is one line, not the end of the list: it is
    # passed over, and the lines after it are read as they would be without it.
    it "passes over a line with no base form, and reads the lines after it" do
      morphology = described_class.new(dictionary_with(extra: { "noun" => ["boxes\n", "\n", "mice mouse\n"] }))

      expect(morphology.base_forms("mice", "noun")).to eq ["mouse"]
      expect(morphology.base_forms("boxes", "noun")).to eq %w[boxe box]
    end

    # A rule that would take the whole word leaves no base form: an answer of nothing is not a word
    # the dictionary holds, so it is dropped rather than offered.
    it "makes no base form of a word a rule would leave empty" do
      morphology = described_class.new(dictionary_with)

      expect(morphology.base_forms("s", "noun")).to eq []
    end

    # The directory a dictionary is in is named as a string or as a path, and a path is not a
    # string: both are read.
    it "reads the lists of a directory named as a path" do
      morphology = described_class.new(Pathname.new(dictionary_with(extra: { "noun" => ["mice mouse\n"] })))

      expect(morphology.base_forms("mice", "noun")).to eq ["mouse"]
    end

    # A directory named from where the program is is the one meant, so a run that says where it is
    # and then names a dictionary beside it reads that dictionary.
    it "reads the lists of a directory named from where the program is" do
      directory = dictionary_with(extra: { "noun" => ["mice mouse\n"] })

      Dir.chdir(File.dirname(directory)) do
        expect(described_class.new(File.basename(directory)).base_forms("mice", "noun")).to eq ["mouse"]
      end
    end

    # Whether a list holds a form is asked about a form however it is written, and about a part of
    # speech the dictionary may hold no list for.
    it "answers whether a list holds a form, however it is written" do
      morphology = described_class.new(dictionary_with(extra: { "noun" => ["mice mouse\n"] }))

      expect(morphology.listed?("Mice", "noun")).to be true
      expect(morphology.listed?(:mice, "noun")).to be true
      expect(morphology.listed?("mice", :pronoun)).to be false
    end

    # A base form a list names is not also offered as a rule's reading of the same form.
    it "names a base form once, though a list and a rule both reach it" do
      morphology = described_class.new(dictionary_with(extra: { "noun" => ["boxes box\n"] }))

      expect(morphology.base_forms_with_pos("boxes").count(%w[box noun])).to eq 1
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
      expect(pairs.map(&:last) - %w[noun verb adj adv]).to be_empty
    end

    # Two readings can leave a form of the same length in different parts of speech, and then the
    # part of speech decides: "flies" is read as -ies in the noun and in the verb, and the noun is
    # tried first. The whole answer is stated, because the order of everything after the first two
    # is what tells a reading of this form from a reading of a following one.
    it "answers an earlier part of speech before a later one where the endings are as long" do
      pairs = described_class.new(fixture).base_forms_with_pos("flies")

      expect(pairs).to eq [%w[fly noun], %w[fly verb], %w[flie verb], %w[fli verb], %w[flie noun]]
    end

    # A part of speech's rules are tried in the order they are written, so where two of them leave
    # a form of the same length, the rule nearer the front answers first: "bigger" is -er to nothing
    # before it is -er to e.
    it "answers a rule written first before one written later at the same length" do
      pairs = described_class.new(fixture).base_forms_with_pos("bigger")

      expect(pairs).to eq [%w[bigg adj], %w[bigge adj]]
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

    # An index line may name one synset twice, which is the dictionary saying the term has two
    # senses there rather than the reader reaching one twice: the reference reader answers both,
    # and so does this one, in the order the line gives them.
    it "answers a sense its index line names twice, twice" do
      words = Words::Wordnet.new(:pure, dictionary_indexing(["zz-twice n 2 0 2 0 00015388 00015388\n"]))

      begin
        expect(words.find("zz-twice").synset_ids).to eq %w[n00015388 n00015388]
      ensure
        words.close!
      end
    end

    # A term read under two entries reaches one sense twice, and one sense is answered once: the
    # plural rule takes this word to its own base form, and both name the same synset.
    it "answers a sense reached through two entries once" do
      words = Words::Wordnet.new(:pure,
                                 dictionary_indexing(["zz-box n 1 0 1 0 00015388\n",
                                                      "zz-boxes n 1 0 1 0 00015388\n"]))

      begin
        expect(words.find("zz-boxes").synset_ids).to eq %w[n00015388]
      ensure
        words.close!
      end
    end
  end
end
