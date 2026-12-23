# frozen_string_literal: true

# The depth of a part of speech's whole taxonomy, which is the figure Leacock-Chodorow scales a path
# by: the longest climb from a root down to any sense of that part of speech, counting a simulated
# root for every part of speech but nouns. The figure is worked out by one read of the part of
# speech's data file, and kept for the dictionary it was read from.
RSpec.describe Words::TaxonomyDepth do
  subject(:depth) { described_class }

  # The fixture dictionary laid out at the offsets its synsets name.
  let(:fixture) { PaddedDictionary.for_fixture }

  # A process that opens the dictionary again holds none of the depths this one has worked out.
  def forget_depths
    described_class.instance_variable_get(:@depths).clear
  end

  # The depth of a part of speech read through a fresh connection.
  def depth_of(connection, pos)
    depth.of(connection, pos)
  end

  describe "over the fixture dictionary" do
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    before { forget_depths }

    after { words.close! }

    it "answers the depth of the nouns, and of every part of speech that needs a simulated root" do
      expect(depth_of(words.wordnet_connection, "n")).to eq 13
      expect(depth_of(words.wordnet_connection, "v")).to eq 4
      expect(depth_of(words.wordnet_connection, "a")).to eq 1
      expect(depth_of(words.wordnet_connection, "s")).to eq 1
      expect(depth_of(words.wordnet_connection, "r")).to eq 1
    end

    # `a` is taken over the heads and the satellites together, which is what NLTK's all_synsets("a")
    # reads; `s` is taken over the satellites alone, and a satellite hangs from a head it does not
    # climb through, so neither is more than the simulated root.
    it "measures the adjectives over the heads and the satellites, and the satellites alone" do
      expect(depth_of(words.wordnet_connection, "a")).to eq depth_of(words.wordnet_connection, "s")
    end
  end

  describe "over a dictionary whose hypernym pointers hold a cycle" do
    let(:dictionary) { CyclicDictionary.for_examples }
    let(:words) { Words::Wordnet.new(:pure, dictionary) }

    before { forget_depths }

    after { words.close! }

    it "refuses the noun walk, naming a sense of the cycle" do
      expect { depth_of(words.wordnet_connection, "n") }
        .to raise_error(Words::BadWordnetDataset, /hold a cycle at \d{8}/)
    end
  end

  # A depth is a walk of the whole data file, which is the one cost that would show at open if it
  # were paid there. It is paid the first time it is asked for, once for the dictionary, and never
  # by a lookup that does not ask.
  describe "when a depth is worked out" do
    # The files a block reads, by their names.
    def files_read
      seen = []
      %i[open read readlines binread foreach].each do |name|
        allow(File).to receive(name).and_wrap_original do |original, *args, **kwargs, &block|
          seen << File.basename(args.first.to_s)
          original.call(*args, **kwargs, &block)
        end
      end
      yield
      seen
    end

    before { forget_depths }

    it "reads a dictionary's data.noun for the noun depth once, however many readers ask" do
      first = Words::Wordnet.new(:pure, fixture)
      second = Words::Wordnet.new(:pure, fixture)

      seen = files_read do
        expect(depth_of(first.wordnet_connection, "n")).to eq 13
        expect(depth_of(second.wordnet_connection, "n")).to eq 13
      end

      expect(seen.count("data.noun")).to eq 1
    ensure
      first&.close!
      second&.close!
    end

    it "does not read a data file for the depth when a dictionary is opened or a word is found" do
      # The fixture is laid out on first use, and laying it out copies and reads its data files.
      # It is asked for before the reads are counted, so that the count holds only the reads the
      # dictionary itself makes.
      fixture

      dictionary = nil
      at_open = files_read { dictionary = Words::Wordnet.new(:pure, fixture) }
      at_find = files_read { dictionary.find("mouse") }

      expect(at_open).not_to include("data.noun", "data.verb", "data.adj", "data.adv")
      expect(at_find).not_to include("data.noun", "data.verb", "data.adj", "data.adv")
    ensure
      dictionary&.close!
    end
  end

  describe "over Princeton WordNet 3.0", :slow do
    let(:dataset) { RSpec.configuration.wordnet_dataset }
    let(:words) { Words::Wordnet.new(:pure, dataset) }

    before do
      skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
      skip "this dictionary is not Princeton WordNet 3.0" unless words.wordnet_connection.edition == :princeton_30
    end

    after { words.close! if dataset }

    it "answers the depth of the nouns" do
      expect(depth_of(words.wordnet_connection, "n")).to eq 19
    end

    # `restrain` and `inhibit` are each other's hypernym, and the verb walk meets the cycle.
    it "refuses the verb walk, which meets the cycle the verbs hold" do
      expect { depth_of(words.wordnet_connection, "v") }
        .to raise_error(Words::BadWordnetDataset, /hold a cycle/)
    end
  end

  describe "over Open English WordNet 2025", :slow do
    let(:dataset) { RSpec.configuration.oewn_dataset }
    let(:words) { Words::Wordnet.new(:pure, dataset) }

    before do
      skip "no Open English WordNet dictionary: set WORDS_OEWN to a directory of data files" unless dataset
      skip "this dictionary is not Open English WordNet 2025" unless words.wordnet_connection.edition == :oewn_2025
    end

    after { words.close! if dataset }

    it "answers the depth of the nouns and the verbs, which hold no cycle" do
      expect(depth_of(words.wordnet_connection, "n")).to eq 19
      expect(depth_of(words.wordnet_connection, "v")).to eq 18
    end
  end
end
