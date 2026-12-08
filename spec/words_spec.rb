# frozen_string_literal: true

RSpec.describe Words::Wordnet do
  let(:fixture) { File.expand_path("fixtures/wordnet", __dir__) }

  describe "the constructor" do
    it "rejects a connector it does not support" do
      expect { described_class.new(:rubbish) }.to raise_error(Words::BadWordnetConnector)
    end

    it "rejects a directory that holds no WordNet dictionary" do
      expect { described_class.new(:pure, "/lib") }.to raise_error(Words::BadWordnetDataset)
    end

    it "answers a request for the Tokyo Cabinet backend with the pure one, silently" do
      words = nil
      warnings = capture_warnings { words = described_class.new(:tokyo, fixture) }

      expect(words.connection_type).to eq :pure
      expect(warnings).to be_empty
    ensure
      words&.close!
    end
  end

  describe "a pure connection" do
    subject(:words) { described_class.new(:pure, fixture) }

    after { words.close! }

    it "is not nil" do
      expect(words).not_to be_nil
    end

    it "holds a pure connection" do
      expect(words.wordnet_connection).to be_a Words::PureWordnetConnection
    end

    it "is open" do
      expect(words.connected?).to be true
    end

    it "gives the dictionary directory it found" do
      expect(File.realpath(words.wordnet_path.to_s)).to eq File.realpath(fixture)
    end

    it "reports itself as connected in to_s" do
      expect(words.to_s).to match(/Words running in pure mode using wordnet files found at .*/)
    end

    it "reports itself as closed in to_s once closed" do
      words.close!

      expect(words.to_s).to eq "Words not connected"
    end

    it "is closed once closed" do
      words.close!

      expect(words.connected?).to be false
    end

    it "is open again once reopened" do
      words.close!
      words.open!

      expect(words.connected?).to be true
    end

    it "refuses a find while closed" do
      words.close!

      expect { words.find("test") }.to raise_error(Words::NoWordnetConnection)
    end

    it "reports its connection type" do
      expect(words.connection_type).to be :pure
    end

    it "returns nil for a word the dictionary does not hold" do
      expect(words.find("lksdhflasdf;lkjdsfkljsdlkfjsadlkf")).to be_nil
    end

    # The guard is a real question now: it answers whether Princeton's evocation release has been
    # fetched, so the example says what the machine has rather than reading what this one has.
    it "answers its evocation guard with whether the release is installed" do
      allow(Words::Data::Evocation).to receive(:installed?).and_return(false)
      expect(words.evocations?).to be false

      allow(Words::Data::Evocation).to receive(:installed?).and_return(true)
      expect(words.evocations?).to be true
    end

    it "holds no evocation support on the connector either" do
      expect(words.wordnet_connection).not_to respond_to(:evocations)
    end

    # A text names its words over and over, and reading the index files again for each is what made
    # a lookup of a word already seen cost as much as the first: the connection remembers what it
    # found, up to a count, so that a program walking a dictionary does not hold every word it met.
    describe "a word looked up more than once" do
      before { allow(words.wordnet_connection).to receive(:homographs_of).and_call_original }

      it "answers a word it has answered already from what it remembers" do
        first = words.find("mouse")
        second = words.find("mouse")

        expect(second.synset_ids).to eq first.synset_ids
        expect(words.wordnet_connection).to have_received(:homographs_of).once
      end

      it "remembers a word in any case and with a space for the underscore" do
        words.find("computer mouse")
        words.find("Computer Mouse")

        expect(words.wordnet_connection).to have_received(:homographs_of).once
      end

      it "remembers a word the dictionary does not hold, since a text names its names again" do
        expect(words.find("lksdhflasdf;lkjdsfkljsdlkfjsadlkf")).to be_nil
        expect(words.find("lksdhflasdf;lkjdsfkljsdlkfjsadlkf")).to be_nil

        expect(words.wordnet_connection).to have_received(:homographs_of).once
      end

      it "forgets what it remembers when the connection is closed and opened again" do
        words.find("mouse")
        words.close!
        words.open!
        words.find("mouse")

        expect(words.wordnet_connection).to have_received(:homographs_of).twice
      end
    end
  end
end
