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

    it "answers a request for the Tokyo Cabinet backend with the pure one, and says so" do
      words = nil
      warnings = capture_warnings { words = described_class.new(:tokyo, fixture) }

      expect(words.connection_type).to eq :pure
      expect(warnings.join).to match(/rufus-tokyo/)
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
      expect(words.wordnet_connection).to be_kind_of Words::PureWordnetConnection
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

    it "answers its evocation guard with false, since evocations are gone" do
      expect(words.evocations?).to be false
    end

    it "holds no evocation support on the connector either" do
      expect(words.wordnet_connection).not_to respond_to(:evocations)
    end
  end
end
