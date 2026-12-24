# frozen_string_literal: true

# The calls version 0.4.6 documented in its README, run against this version. Anything a program
# written in 2010 does is meant to go on working, or to be answered with a warning that says what
# to use instead, so this is where a break shows.
RSpec.describe "the calls version 0.4.6 documented" do
  let(:fixture) { PaddedDictionary.for_fixture }

  def wordnet(*arguments)
    Words::Wordnet.new(*arguments)
  end

  after { @wordnet&.close! }

  # The two evocation examples are about a machine with no evocation release installed, which is
  # what 0.4.6 answered on every machine. They name no data directory rather than reading whatever
  # the machine running the suite happens to have fetched.
  around do |example|
    original = ENV.fetch("WORDS_DATA_DIR", nil)
    ENV["WORDS_DATA_DIR"] = "" if example.metadata[:no_data_dir]
    example.run
  ensure
    ENV["WORDS_DATA_DIR"] = original
  end

  it "opens, closes and reopens a connection, and names its type" do
    @wordnet = wordnet(:pure, fixture)

    expect(@wordnet.connected?).to be true
    expect(@wordnet.connection_type).to eq :pure

    @wordnet.close!
    expect(@wordnet.connected?).to be false

    @wordnet.open!
    expect(@wordnet.connected?).to be true
  end

  # The Tokyo Cabinet backend, and the rufus-tokyo dependency that drove it, are gone, and `:tokyo` is
  # an accepted name for the backend that answers in its place. It answers the same things, so there
  # is nothing for a warning to tell a program to do: a call written in 2010 goes quiet and works.
  it "answers a request for the Tokyo backend from the pure one, silently" do
    warnings = capture_warnings { @wordnet = wordnet(:tokyo, fixture) }

    expect(@wordnet.connection_type).to eq :pure
    expect(@wordnet.connected?).to be true
    expect(warnings).to be_empty
  end

  # The call exactly as 0.4.6 documented it: no dictionary name, so the command finds the one the
  # machine has. The dictionary is installed where a search looks, and the call answers it with no
  # word on standard error.
  it "answers the 0.4.6 call `Words::Wordnet.new(:tokyo)`, finding the installed dictionary" do
    install_fixture_dictionary do
      warnings = capture_warnings { @wordnet = wordnet(:tokyo) }

      expect(@wordnet.connected?).to be true
      expect(@wordnet.find("bat")).not_to be_nil
      expect(warnings).to be_empty
    end
  end

  # A dictionary in the data directory a search reads, as `words data install` leaves one: a copy of
  # the padded fixture under the release's directory.
  def install_fixture_dictionary
    original = ENV.fetch("WORDS_DATA_DIR", nil)
    Dir.mktmpdir("words-installed-fixture") do |root|
      directory = File.join(root, "wordnet", "princeton-3.0")
      FileUtils.mkdir_p(directory)
      FileUtils.cp_r("#{fixture}/.", directory)
      ENV["WORDS_DATA_DIR"] = root
      yield
    end
  ensure
    ENV["WORDS_DATA_DIR"] = original
  end

  # The name is an alias, not a second backend: the two names answer the same object, so a program
  # that stored `:tokyo` and one that asked for `:pure` read the same senses.
  it "answers :tokyo with what :pure answers" do
    tokyo = wordnet(:tokyo, fixture)
    pure = wordnet(:pure, fixture)

    expect(tokyo.find("bat").to_s).to eq pure.find("bat").to_s
    expect(tokyo.find("mouse").nouns.last.gloss).to eq pure.find("mouse").nouns.last.gloss
  ensure
    tokyo&.close!
    pure&.close!
  end

  # The third argument of the old constructor named a built dataset, which this version does not
  # read: the dictionary is named as the second argument and a lookup reads its own files. A
  # program that passed one goes on working, and is told once where the argument went.
  it "says so once when a built dataset is named, and reads the dictionary anyway" do
    warnings = capture_warnings { @wordnet = wordnet(:pure, fixture, "/nowhere/data.tct") }

    expect(@wordnet.connected?).to be true
    expect(@wordnet.find("bat")).not_to be_nil
    expect(warnings.join).to match(/no longer read/)
  end

  # The README showed "bat, noun/verb" for a word the dictionary holds as both, so this walks one
  # of those: a lemma whose parts of speech are named in the order the index writes them.
  it "walks a word the way the README walked it" do
    @wordnet = wordnet(:pure, fixture)
    lemma = @wordnet.find("dog")

    expect(lemma.to_s).to eq "dog, noun/verb"
    expect(lemma.available_pos).to eq %i[noun verb]
    expect(lemma.nouns).to all(be_a(Words::Synset))
    expect(lemma.noun_ids).to eq %w[n02084071 n10114209 n10023039 n09886220 n07676602 n03901548 n02710044]
    expect(lemma.verb_ids).to eq %w[v02001858]
    expect(lemma.verbs?).to be true
    expect(lemma.synsets(:noun).map(&:synset_id)).to eq lemma.noun_ids
  end

  it "reads a sense's gloss, its words and its lexical description" do
    @wordnet = wordnet(:pure, fixture)
    sense = @wordnet.find("mouse").nouns.last

    expect(sense.gloss).to start_with "a hand-operated electronic device"
    expect(sense.words).to eq ["mouse", "computer mouse"]
    expect(sense.lexical_description).to eq "nouns denoting man-made objects"
  end

  it "walks a semantic relation and a word-to-word one" do
    @wordnet = wordnet(:pure, fixture)
    semantic = @wordnet.synset("n02806379").relations.first

    expect(semantic.to_s).to eq "Semantic hypernym relation between n02806379 and n03053474"
    expect(semantic.is_semantic?).to be true
    expect(semantic.source_word).to be_nil
    expect(semantic.destination).to be_a Words::Synset

    word_to_word = @wordnet.find("mouse").nouns.last.derivationally_related_forms.first

    expect(word_to_word.is_semantic?).to be false
    expect(word_to_word.source_word).to eq "mouse"
    expect(word_to_word.destination_word).to eq "mouse"
    expect(word_to_word.destination).to be_a Words::Synset
  end

  # Evocations read a dataset WordNet stopped publishing and this version fetches rather than ships,
  # so a machine without the download answers nil, which is what every dictionary answered in 0.4.6.
  it "answers a sense's evocations with nil, as it did, and says what to use instead", :no_data_dir do
    @wordnet = wordnet(:pure, fixture)
    sense = @wordnet.find("bat").nouns.first

    warnings = capture_warnings { expect(sense.evocations).to be_nil }

    expect(@wordnet.evocations?).to be false
    expect(warnings.join).to match(/evocations/)
  end

  it "gives each warning once, however often the call is made", :no_data_dir do
    @wordnet = wordnet(:pure, fixture)
    sense = @wordnet.find("bat").nouns.first

    warnings = capture_warnings do
      3.times { sense.evocations }
      3.times { wordnet(:pure, fixture, "/nowhere/data.tct").close! }
    end

    expect(warnings.count { |line| line.include?("evocations") }).to eq 1
    expect(warnings.count { |line| line.include?("no longer read") }).to eq 1
  end
end
