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
  def expect_pair(one, other, score, measure = :path)
    expect_score(one.similarity(other, measure), score)
    expect_score(other.similarity(one, measure), score)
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

      %i[res foo].each do |measure|
        expect { dog.similarity(bat, measure) }
          .to raise_error(ArgumentError, /:path.*:wup.*:lch/)
      end
    end
  end

  describe "the name NLTK gives a sense over the fixture dictionary" do
    let(:fixture) { PaddedDictionary.for_fixture }
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    after { words.close! }

    it "names a sense by its first lemma, part of speech and place in the index" do
      expect(Words::HypernymPaths.nltk_name_of(words.synset("n02084071"))).to eq("dog.n.01")
      expect(Words::HypernymPaths.nltk_name_of(words.synset("n10023039"))).to eq("dog.n.03")
      expect(Words::HypernymPaths.nltk_name_of(words.synset("n02139199"))).to eq("bat.n.01")
    end

    it "names a sense the index does not list under its first lemma by its id in place of the place" do
      expect(Words::HypernymPaths.nltk_name_of(words.synset("n09908025"))).to eq("chap.n.n09908025")
    end
  end

  describe "by Leacock-Chodorow over the fixture dictionary" do
    let(:fixture) { PaddedDictionary.for_fixture }
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    before { Words::TaxonomyDepth.instance_variable_get(:@depths).clear }

    after { words.close! }

    it "scores two nouns by the shortest path, scaled by the depth of the noun taxonomy" do
      dog = words.synset("n02084071")

      expect_pair(dog, words.synset("n02139199"), 1.6486586255873816, :lch)
      expect_pair(dog, words.synset("n02330245"), 1.466337068793427, :lch)
    end

    it "scores a sense with itself as the taxonomy's depth twice, and with its root by the steps between" do
      dog = words.synset("n02084071")

      expect_pair(dog, dog, 3.258096538021482, :lch)
      expect_pair(dog, words.synset("n00001740"), 1.0608719606852628, :lch)
    end

    it "scores two verbs, joining their trees with a simulated root" do
      chase = words.synset("v02001858")

      expect_pair(chase, words.synset("v01212115"), 0.0, :lch)
      expect_pair(chase, chase, 2.0794415416798357, :lch)
    end

    it "scores a satellite adjective with itself by the adjective taxonomy's depth" do
      balmy = words.synset("a02074929")

      expect_pair(balmy, balmy, 0.6931471805599453, :lch)
    end

    it "scores a head adjective with itself by the adjective taxonomy's depth" do
      insane = words.synset("a02074092")

      expect_pair(insane, insane, 0.6931471805599453, :lch)
    end

    it "refuses two senses the data files write under different parts of speech letters" do
      balmy = words.synset("a02074929")
      insane = words.synset("a02074092")
      dog = words.synset("n02084071")
      chase = words.synset("v02001858")

      expect { balmy.similarity(insane, :lch) }
        .to raise_error(ArgumentError, /:lch|Leacock-Chodorow/)
      expect { dog.similarity(chase, :lch) }
        .to raise_error(ArgumentError, /:lch|Leacock-Chodorow/)
    end
  end

  describe "by Wu-Palmer over the fixture dictionary" do
    let(:fixture) { PaddedDictionary.for_fixture }
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    after { words.close! }

    it "scores two nouns by the common ancestor they hang from and the steps below it" do
      dog = words.synset("n02084071")
      bat = words.synset("n02139199")
      mouse = words.synset("n02330245")

      expect_pair(dog, bat, 0.8461538461538461, :wup)
      expect_pair(dog, mouse, 0.8148148148148148, :wup)
      expect_pair(bat, mouse, 0.88, :wup)
    end

    it "scores the steps below the subsumer by the shortest path to it" do
      dog = words.synset("n02084071")

      expect_pair(dog, words.synset("n01471682"), 0.8181818181818182, :wup)
      expect_pair(dog, words.synset("n01466257"), 0.8421052631578947, :wup)
      expect_pair(words.synset("n00007846"), words.synset("n00002684"), 0.6666666666666666, :wup)
    end

    it "scores a sense with itself below 1.0, and with its root by the steps between" do
      dog = words.synset("n02084071")

      expect_pair(dog, dog, 0.9285714285714286, :wup)
      expect_pair(dog, words.synset("n00001740"), 0.2, :wup)
    end

    it "scores two verbs, joining their trees with a simulated root" do
      chase = words.synset("v02001858")

      expect_pair(chase, words.synset("v01212115"), 0.2222222222222222, :wup)
      expect_pair(chase, words.synset("v01911888"), 0.25, :wup)
    end

    it "scores senses of different parts of speech, both trees joined by a simulated root" do
      expect_pair(words.synset("n02084071"), words.synset("v02001858"), 0.14285714285714285, :wup)
      expect_pair(words.synset("n02084071"), words.synset("a02074092"), 0.16666666666666666, :wup)
    end

    it "scores two adjectives, one a satellite of the other, and a sense with itself as 1.0" do
      balmy = words.synset("a02074929")

      expect_pair(balmy, words.synset("a02074092"), 0.5, :wup)
      expect_pair(balmy, balmy, 1.0, :wup)
    end

    it "breaks a tie between equally deep subsumers by NLTK's synset name" do
      dog = words.synset("n10023039")

      expect_pair(dog, words.synset("n09908025"), 0.9473684210526315, :wup)
    end
  end

  # A sense inside a cycle of hypernym pointers hangs from no root, but the distance between a
  # sense and itself is known at once and never walks the cycle.
  describe "over a dictionary whose hypernym pointers hold a cycle" do
    let(:dictionary) { CyclicDictionary.for_examples }
    let(:words) { Words::Wordnet.new(:pure, dictionary) }

    after { words.close! }

    it "scores a sense inside a cycle with itself as 1.0 by path and does not raise" do
      [CyclicDictionary::FIRST_ID, CyclicDictionary.second_id].each do |id|
        synset = words.synset(id)

        expect_score(synset.similarity(synset, :path), 1.0)
      end
    end

    it "answers nil by Wu-Palmer for a sense inside a cycle, and does not raise" do
      [CyclicDictionary::FIRST_ID, CyclicDictionary.second_id].each do |id|
        synset = words.synset(id)

        expect(synset.similarity(synset, :wup)).to be_nil
      end
    end

    it "refuses to read the noun taxonomy's depth, which a cycle of hypernym pointers names no root of" do
      [CyclicDictionary::FIRST_ID, CyclicDictionary.second_id].each do |id|
        synset = words.synset(id)

        expect { synset.similarity(synset, :lch) }.to raise_error(Words::BadWordnetDataset)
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

    it "scores a dog with a cat and with a run by Wu-Palmer" do
      dog = words.synset("n02084071")

      expect_pair(dog, words.synset("n02121620"), 0.8571428571428571, :wup)
      expect_pair(dog, words.synset("v01926311"), 0.14285714285714285, :wup)
    end

    it "scores a run with a walk and restrain with a walk by Wu-Palmer, through a simulated root" do
      expect_pair(words.synset("v01926311"), words.synset("v01904930"), 0.2857142857142857, :wup)
      expect_pair(words.synset("v02422663"), words.synset("v01904930"), 0.3333333333333333, :wup)
    end

    it "scores a dog with a cat and with itself by Leacock-Chodorow" do
      dog = words.synset("n02084071")

      expect_pair(dog, words.synset("n02121620"), 2.0281482472922856, :lch)
      expect_pair(dog, dog, 3.6375861597263857, :lch)
    end

    it "scores an insane adjective with a sane one below zero, since the path is wide as the taxonomy" do
      expect_pair(words.synset("a02074092"), words.synset("a02073443"), -0.4054651081081644, :lch)
    end

    it "refuses to read the verb taxonomy's depth, which a cycle of hypernym pointers holds" do
      expect { words.synset("v01926311").similarity(words.synset("v01904930"), :lch) }
        .to raise_error(Words::BadWordnetDataset)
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

    it "scores a dog with a cat, and a run with a walk, by Wu-Palmer" do
      expect_pair(words.synset("n01686848"), words.synset("n01721969"), 0.8571428571428571, :wup)
      expect_pair(words.synset("v01986651"), words.synset("v01965248"), 0.5714285714285714, :wup)
    end

    it "scores pairs whose steps below the subsumer take a shorter way than the climb" do
      expect_pair(words.synset("n12797404"), words.synset("n13168798"), 0.3333333333333333, :wup)
      expect_pair(words.synset("n06295716"), words.synset("n13266721"), 0.2, :wup)
      expect_pair(words.synset("n12712634"), words.synset("n12828535"), 0.47058823529411764, :wup)
    end

    it "breaks a tie between equally deep subsumers by NLTK's synset name" do
      expect_pair(words.synset("n01471093"), words.synset("n12829463"), 0.7, :wup)
    end

    it "scores a dog with a cat, a run with a walk, and a run with a think by Leacock-Chodorow" do
      expect_pair(words.synset("n01686848"), words.synset("n01721969"), 2.0281482472922856, :lch)
      expect_pair(words.synset("v01986651"), words.synset("v01965248"), 2.1972245773362196, :lch)
      expect_pair(words.synset("v01986651"), words.synset("v00720723"), 1.6376087894007967, :lch)
    end
  end
end
