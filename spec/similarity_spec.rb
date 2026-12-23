# frozen_string_literal: true

# How similar two senses are, by the measures the gem offers. The figures are NLTK 3.10.4's, with
# its defaults, including the root it simulates to join trees that do not meet: a pair is scored
# whether the two senses are nouns or not, and either order answers the same figure.
RSpec.describe "the similarity of two senses" do
  # Two floats, compared to the precision NLTK's figures are quoted at.
  def expect_score(actual, expected)
    expect(actual).to be_within(1e-12).of(expected)
  end

  # A pair scored in both orders, each against the same figure.
  def expect_pair(one, other, score)
    expect_score(one.similarity(other, :path), score)
    expect_score(other.similarity(one, :path), score)
  end

  describe "over the fixture dictionary" do
    let(:fixture) { PaddedDictionary.for_fixture }
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    after { words.close! }

    it "scores two nouns by the shortest path between them" do
      dog = words.synset("n02084071")

      expect_pair(dog, words.synset("n02139199"), 0.2)
      expect_pair(dog, words.synset("n02330245"), 0.16666666666666666)
      expect_pair(words.synset("n02139199"), words.synset("n02330245"), 0.25)
    end

    it "scores a sense with itself as 1.0, and with its root by the steps between" do
      dog = words.synset("n02084071")

      expect_pair(dog, dog, 1.0)
      expect_pair(dog, words.synset("n00001740"), 0.1111111111111111)
    end

    it "scores two verbs, joining their trees with a simulated root" do
      chase = words.synset("v02001858")

      expect_pair(chase, words.synset("v01212115"), 0.125)
      expect_pair(chase, words.synset("v01911888"), 0.2)
    end

    it "scores senses of different parts of speech, both trees joined by a simulated root" do
      expect_pair(words.synset("n02084071"), words.synset("v02001858"), 0.07692307692307693)
      expect_pair(words.synset("n02084071"), words.synset("a02074092"), 0.09090909090909091)
    end

    it "scores two adjectives, one a satellite of the other" do
      balmy = words.synset("a02074929")

      expect_pair(balmy, words.synset("a02074092"), 0.3333333333333333)
      expect_pair(balmy, balmy, 1.0)
    end

    it "refuses a measure it does not offer, naming the ones it does" do
      dog = words.synset("n02084071")
      bat = words.synset("n02139199")

      %i[wup lch res foo].each do |measure|
        expect { dog.similarity(bat, measure) }
          .to raise_error(ArgumentError, /:path/)
      end
    end
  end

  # A sense inside a cycle of hypernym pointers hangs from no root, but the distance between a
  # sense and itself is known at once and never walks the cycle.
  describe "over a dictionary whose hypernym pointers hold a cycle" do
    let(:dictionary) { CyclicDictionary.for_examples }
    let(:words) { Words::Wordnet.new(:pure, dictionary) }

    after { words.close! }

    it "scores a sense inside a cycle with itself as 1.0 and does not raise" do
      [CyclicDictionary::FIRST_ID, CyclicDictionary.second_id].each do |id|
        synset = words.synset(id)

        expect_score(synset.similarity(synset, :path), 1.0)
      end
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

    it "scores a dog with a cat and with a run" do
      dog = words.synset("n02084071")

      expect_pair(dog, words.synset("n02121620"), 0.2)
      expect_pair(dog, words.synset("v01926311"), 0.07692307692307693)
    end

    it "scores a run with a walk and restrain with a walk, through a simulated root" do
      expect_pair(words.synset("v01926311"), words.synset("v01904930"), 0.25)
      expect_pair(words.synset("v02422663"), words.synset("v01904930"), 0.2)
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

    it "scores a dog with a cat" do
      expect_pair(words.synset("n01686848"), words.synset("n01721969"), 0.2)
    end
  end
end
