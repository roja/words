# frozen_string_literal: true

RSpec.describe Words::Synset do
  # The fixture laid out at the offsets its synsets name, which is where a data file puts them.
  let(:fixture) { PaddedDictionary.for_fixture }
  let(:words) { Words::Wordnet.new(:pure, fixture) }

  after { words.close! }

  describe "a synset found by its id" do
    it "answers with the synset the dictionary holds under that id" do
      synset = words.synset("n02139199")

      expect(synset).to be_a described_class
      expect(synset.synset_id).to eq "n02139199"
      expect(synset.words).to eq %w[bat chiropteran]
    end

    it "reads a satellite adjective, whose id begins with s" do
      expect(words.synset("s00020103").words).to eq %w[outback remote]
    end

    it "reads an adverb, whose id begins with r" do
      expect(words.synset("r00085811").words).to eq %w[quickly rapidly speedily chop-chop apace]
    end

    it "reads the same synset from the adjective letter the index gives it" do
      expect(words.synset("a00020103").words).to eq words.synset("s00020103").words
    end

    # An id names a byte offset in one edition's data file. An id this edition holds no synset at is
    # refused with the edition named rather than answered with nil, because a program that stores ids
    # reads a nil as an answer and carries on with the wrong one.
    it "says plainly which edition holds no synset at an id" do
      expect { words.synset("n99999999") }
        .to raise_error(Words::BadWordnetDataset, /no synset begins at n99999999 in Princeton WordNet 3\.0/)
    end

    # An id whose offset lands in the notice at the head of a data file names no synset: the line
    # read there is the licence, and answering it would answer with the notice's words.
    it "refuses an id that lands in the notice at the head of a data file" do
      %w[n00000001 a00000001 v00000001 r00000001].each do |id|
        expect { words.synset(id) }.to raise_error(Words::BadWordnetDataset, /no synset begins at #{id}/)
      end
    end

    # An id whose letter is the satellites' names a satellite, and a head adjective is written under
    # the adjectives' letter: an "s" id at the offset of a head names no sense the dictionary holds,
    # rather than naming the adjective the satellite hangs from.
    it "refuses a satellite id whose offset holds an adjective that hangs from nothing" do
      expect(words.synset("a00013887").synset_type).to be :adjective
      expect { words.synset("s00013887") }.to raise_error(Words::BadWordnetDataset, /no synset begins at s00013887/)
    end

    it "reads a satellite under either letter, since its index writes it as an adjective" do
      expect(words.synset("s00020103").synset_type).to be :adjective_satallite
      expect(words.synset("a00020103").synset_type).to be :adjective_satallite
    end

    it "refuses an id that is not a synset id at all" do
      ["not a synset", "", nil].each do |id|
        expect { words.synset(id) }.to raise_error(Words::BadWordnetDataset, /no synset begins at/)
      end
    end

    it "refuses a lookup while closed" do
      words.close!

      expect { words.synset("n02139199") }.to raise_error(Words::NoWordnetConnection)
    end

    it "names the words a caller can reach from it, as a lookup does" do
      through_lookup = words.find("bat").synset_ids.find { |id| id == "n02139199" }
      through_id = words.synset(through_lookup)

      expect(through_id.words).to eq words.find("bat").synsets.find { |s| s.synset_id == "n02139199" }.words
      expect(through_id.gloss).to eq words.find("bat").synsets.find { |s| s.synset_id == "n02139199" }.gloss
    end
  end

  # A synset built from an id alone was found under no word, so it has no base form to answer. The
  # documented answer is nil rather than an exception, since a program that reads a lemma off a
  # sense it reached by its id reads that nil and carries on.
  describe "the base form a synset answers" do
    it "answers nil for a synset reached by its id, and for the alias" do
      synset = words.synset("n02084071")

      expect(synset.lemma).to be_nil
      expect(synset.word).to be_nil
    end

    it "answers nil for a sense reached through a relation" do
      destination = words.synset("n02139199").relations(:hypernym).first.destination

      expect(destination.synset_id).to eq "n01886756"
      expect(destination.lemma).to be_nil
    end

    it "answers the base form of a synset reached by a lookup" do
      expect(words.find("dogs").nouns.first.lemma).to eq "dog"
      expect(words.find("dog").verbs.first.lemma).to eq "dog"
    end
  end

  describe "the words of a synset" do
    it "drops the marker a satellite adjective's lemma carries in the data files" do
      expect(words.synset("s00020103").words).to eq %w[outback remote]
    end

    it "drops the marker from a lemma's lexical id entry too" do
      expect(words.synset("s00020103").words_with_lexical_ids.map { |word| word[:word] })
        .to eq %w[outback remote]
    end

    it "leaves a lemma of an ordinary adjective as it is" do
      expect(words.find("batty").synsets.first.words).to include("batty")
    end

    # A lemma may hold a dot of its own: "a.m.", "d.o.a.", "H. pylori". Only the last dot of an
    # entry separates the lemma from its lexical id, so cutting at every dot read "H. pylori" as
    # the letter "H".
    it "keeps a lemma that holds a dot of its own whole" do
      expect(words.synset("n01351688").words).to eq ["Heliobacter pylori", "H. pylori"]
      expect(words.synset("n01351688").lexical_ids).to eq %w[0 0]
      expect(words.synset("a00096913").words).to eq ["d.o.a."]
      expect(words.synset("a00130518").words).to eq ["ante meridiem", "a.m."]
    end

    # WordNet marks a satellite adjective's position with (a), (p) or (ip), and all three are
    # markers rather than part of the word.
    it "drops a marker of more than one letter" do
      expect(words.synset("a00014358").words).to eq %w[abounding galore]
      expect(words.synset("a00014358").markers).to eq [nil, "ip"]
    end
  end

  describe "the sense keys of a synset with a dotted lemma" do
    it "names a key for every lemma" do
      expect(words.synset("a00096913").sense_keys).to eq ["d.o.a.%5:00:00:dead:01"]
      expect(words.synset("n01351688").sense_keys)
        .to eq ["heliobacter_pylori%1:05:00::", "h._pylori%1:05:00::"]
      expect(words.synset("a00014358").sense_keys)
        .to eq ["abounding%5:00:00:abundant:00", "galore%5:00:00:abundant:00"]
    end

    it "answers the key of a word asked for by its whole spelling" do
      expect(words.synset("n01351688").sense_key("H. pylori")).to eq "h._pylori%1:05:00::"
    end
  end

  # Every other lemma in the fixture carries an id from 0 to 4, whose base-ten and base-sixteen
  # readings are the same number. This sense's lemma carries the id a, which the dictionary's own
  # index.sense writes as 10 in the key it names.
  describe "the sense key of a lemma whose lexical id is a letter" do
    it "reads the id in base sixteen and writes it in base ten" do
      synset = words.synset("n13720302")

      expect(synset.lexical_ids).to eq %w[a]
      expect(synset.sense_keys).to eq %w[pound%1:23:10::]
    end
  end

  # A synset is built from the line a connector read, so a line the files never write still has to
  # answer rather than raise: a part of speech the files have no number for names no key, and a
  # connector that keeps no relations answers an empty list.
  describe "the sense keys of a synset whose line names what the files do not" do
    def synset_of_type(type, relations = "")
      described_class.new("n02139199", words.wordnet_connection, nil,
                          { "synset_id" => "n02139199", "lexical_filenum" => "05",
                            "synset_type" => type, "words" => "bat.0", "relations" => relations,
                            "gloss" => "a turn trying to get a hit" })
    end

    it "answers no key for a part of speech the files have no number for" do
      expect(synset_of_type("x").sense_keys).to eq []
    end

    it "holds no relation where its line names none" do
      expect(synset_of_type("n", nil).relations).to eq []
      expect(synset_of_type("n", nil).hypernyms?).to be false
    end

    it "refuses to say whether the dictionary ships a sense index while closed" do
      words.close!

      expect { words.wordnet_connection.ships_sense_index? }
        .to raise_error(Words::NoWordnetConnection)
    end
  end

  # A sense key is built from the line the synset is read from, which is where WordNet writes the
  # lemma, the lexicographer's file and the lemma's own id, so a sense index that names no key for
  # one lemma leaves the synset's keys whole rather than leaving a nil in the list.
  describe "the sense keys of a synset its sense index names one key of" do
    # A copy of the fixture with one lemma's line taken out of its sense index.
    def dictionary_without_key(lemma)
      Dir.mktmpdir("words-without-key") do |directory|
        source = File.expand_path("fixtures/wordnet", __dir__)
        FileUtils.cp_r("#{source}/.", directory)
        %w[noun verb adj adv].each { |pos| PaddedDictionary.pad(File.join(directory, "data.#{pos}")) }
        index = File.join(directory, "index.sense")
        kept = File.readlines(index, chomp: true).reject { |line| line.start_with?("#{lemma}%") }
        File.write(index, kept.map { |line| "#{line}\n" }.join)
        yield directory
      end
    end

    it "answers a key for every lemma the line names, and no nil" do
      dictionary_without_key("chiropteran") do |directory|
        held = Words::Wordnet.new(:pure, directory)
        synset = held.synset("n02139199")

        expect(synset.words).to eq %w[bat chiropteran]
        expect(synset.sense_keys).to eq %w[bat%1:05:00:: chiropteran%1:05:00::]
        expect(synset.sense_keys).not_to include nil
        expect(synset.sense_key("chiropteran")).to eq "chiropteran%1:05:00::"
      ensure
        held&.close!
      end
    end
  end

  describe "what a synset says it means" do
    it "reports the definition on its own" do
      expect(words.synset("n00458456").definition).to eq "(baseball) a turn trying to get a hit"
    end

    it "reports the examples on their own" do
      expect(words.synset("n00458456").examples)
        .to eq(["he was at bat when it happened", "he got four hits in four at-bats"])
    end

    it "reports no examples when the gloss holds none" do
      expect(words.synset("n02806379").examples).to eq []
    end

    it "keeps a semicolon inside a definition, which separates no example" do
      expect(words.find("dog").synset_ids).to include "n07676602"

      expect(words.synset("n07676602").definition)
        .to eq "a smooth-textured sausage of minced beef or pork usually smoked; " \
               "often served on a bread roll"
      expect(words.synset("n07676602").examples).to eq []
    end

    it "drops the punctuation that held the examples the gloss quotes" do
      expect(words.synset("s00020103").definition).to eq "inaccessible and sparsely populated"
    end

    # The two glosses below are the shape the data files write where the separator between two
    # examples is a comma, and where the first example follows the definition with no separator
    # at all. Both are read through a synset built from a hash the connection would have answered.
    def synset_with_gloss(gloss)
      described_class.new("n02139199", words.wordnet_connection, nil,
                          { "synset_id" => "n02139199", "lexical_filenum" => "05",
                            "synset_type" => "n", "words" => "bat.0", "relations" => "",
                            "gloss" => gloss })
    end

    it "reads examples the data file separates with a comma" do
      synset = synset_with_gloss("thoroughly or completely; fully; often used as a combining form; " \
                                 '"well-done beef", "well-satisfied customers"; "well-educated"')

      expect(synset.examples).to eq ["well-done beef", "well-satisfied customers", "well-educated"]
      expect(synset.definition).to eq "thoroughly or completely; fully; often used as a combining form"
    end

    it "reads an example that follows the definition with no separator" do
      synset = synset_with_gloss("set down according to a plan:" \
                                 '"a carefully laid table with places set for four people"; ' \
                                 '"stones laid in a pattern"')

      expect(synset.definition).to eq "set down according to a plan:"
      expect(synset.examples).to eq ["a carefully laid table with places set for four people",
                                     "stones laid in a pattern"]
    end

    # A gloss that names its example and then says who wrote it leaves the attribution after the
    # quote, and a definition does not carry the name of the person it was quoted from.
    it "drops an attribution the data file writes after an example" do
      synset = synset_with_gloss("complete change in character or condition; " \
                                 '"the change of a substance into another"; - Henry Miller')

      expect(synset.definition).to eq "complete change in character or condition"
    end

    # Some glosses quote a word inside brackets, and the word is quoted rather than said, so it
    # goes with the examples. What the file leaves of the bracket stays, as WordNet's own reader
    # answers it.
    it "leaves a phrase a gloss quotes inside brackets with its examples" do
      synset = synset_with_gloss("significant progress (especially in the phrase " \
                                 '"make a dent")')

      expect(synset.definition).to eq "significant progress (especially in the phrase )"
      expect(synset.examples).to eq ["make a dent"]
    end

    it "ends a definition at a quote the data file left unpaired" do
      synset = synset_with_gloss("not wearing a jacket; " \
                                 '"a man in shirt sleeves means you are not wearing anything')

      expect(synset.definition).to eq "not wearing a jacket"
    end

    it "still reports the whole gloss, which is what it always did" do
      expect(words.synset("n00458456").gloss)
        .to eq "(baseball) a turn trying to get a hit; \"he was at bat when it happened\"; " \
               "\"he got four hits in four at-bats\""
    end
  end

  describe "the lexical ids of a synset" do
    it "returns the ids rather than the words" do
      synset = words.synset("n02139199")

      expect(synset.lexical_ids).to eq %w[0 0]
      expect(synset.lexical_ids).not_to eq synset.words
    end

    it "leaves the words alone, whichever is asked for first" do
      synset = words.synset("n02139199")

      expect(synset.lexical_ids).to eq %w[0 0]
      expect(synset.words).to eq %w[bat chiropteran]
    end
  end

  describe "the lexical category of a synset" do
    it "is spelled as the word is spelled" do
      expect(words.synset("n02139199").lexical_category).to be :noun_animal
    end

    # A caller written against the spelling this method had until 1.0 goes on working, and is told
    # in one line what the name is now: an alias that says nothing is a call that looks current.
    it "still answers to the spelling it had, and says once what it is called now" do
      answered = nil

      expect { answered = words.synset("n02139199").lexical_catagory }
        .to output(/lexical_catagory is spelled lexical_category/).to_stderr
      expect(answered).to be :noun_animal
    end
  end

  describe "the helpers for the relations of a synset" do
    it "answers for each relation type the data files name" do
      Words::Relation::SYMBOL_TO_RELATION.each_key do |relation_type|
        expect(words.synset("n02139199")).to respond_to("#{relation_type}s?")
        expect(words.synset("n02139199")).to respond_to("#{relation_type}s")
      end
    end

    it "defines them once, at load, rather than on the class for every synset built" do
      before_build = described_class.instance_methods(false).sort
      words.synset("n02139199")
      words.find("bat").synsets.each(&:relations)

      expect(described_class.instance_methods(false).sort).to eq before_build
    end

    it "finds the hypernyms of a synset" do
      expect(words.synset("n02139199").hypernyms?).to be true
      expect(words.synset("n02139199").hypernyms.map { |r| r.destination.synset_id }).to eq %w[n01886756]
    end

    it "answers false for a relation the synset has none of" do
      expect(words.synset("n02139199").antonyms?).to be false
      expect(words.synset("n02139199").antonyms).to eq []
    end
  end

  describe "a relation" do
    let(:hypernym) { words.synset("n02139199").hypernyms.first }

    it "answers whether it is of a relation type named in words" do
      expect(hypernym.relation_type?(:hypernym)).to be true
      expect(hypernym.relation_type?(:hyponym)).to be false
    end

    it "answers whether it is of a relation type named by the symbol in the data files" do
      expect(hypernym.relation_type?("@")).to be true
      expect(hypernym.relation_type?("~")).to be false
    end

    it "answers false for something that names no relation" do
      expect(hypernym.relation_type?(:nonsense)).to be false
      expect(hypernym.relation_type?(nil)).to be false
    end
  end

  describe "two connections on two dictionaries" do
    it "reads each dictionary's own index rather than sharing one" do
      first = fixture
      second = Dir.mktmpdir("words-second")
      begin
        FileUtils.cp_r("#{first}/.", second)
        File.write(File.join(second, "index.noun"),
                   "#{File.read(File.join(second, 'index.noun'))}zebra n 1 1 @ 1 0 02139199\n")

        one = Words::Wordnet.new(:pure, first)
        two = Words::Wordnet.new(:pure, second)

        expect(one.find("zebra")).to be_nil
        expect(two.find("zebra")).not_to be_nil
        expect(two.find("zebra").synsets.first.synset_id).to eq "n02139199"
      ensure
        one&.close!
        two&.close!
        FileUtils.remove_entry(second)
      end
    end
  end
end
