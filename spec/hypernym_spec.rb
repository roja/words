# frozen_string_literal: true

# The climb from a sense to the root of the hypernym tree it hangs from: every path down from a
# root, and the fewest and most steps the way up takes. A sense's parents are the senses its `@`
# pointers name, followed by the senses its `@i` pointers name, each in the order the data line
# writes them, which is the order NLTK 3.10.4 climbs in.
RSpec.describe "a climb up the hypernym tree" do
  # The paths of a sense, each as the ids it climbs through.
  def paths_of(synset)
    synset.hypernym_paths.map { |path| path.map(&:synset_id) }
  end

  describe "over the fixture dictionary" do
    let(:fixture) { PaddedDictionary.for_fixture }
    let(:words) { Words::Wordnet.new(:pure, fixture) }

    after { words.close! }

    it "answers every path down from a root to a sense, in the order the data line writes the parents" do
      expect(paths_of(words.synset("n02084071"))).to eq [
        %w[n00001740 n00001930 n00002684 n00003553 n00004258 n00004475 n00015388 n01466257 n01471682
           n01861778 n01886756 n02075296 n02083346 n02084071],
        %w[n00001740 n00001930 n00002684 n00003553 n00004258 n00004475 n00015388 n01317541 n02084071]
      ]
    end

    it "answers the fewest and the most steps from a root down to a sense" do
      dog = words.synset("n02084071")

      expect(dog.min_depth).to eq 8
      expect(dog.max_depth).to eq 13
    end

    it "answers each step as a sense, as a relation's destination does" do
      dog = words.synset("n02084071")
      path = dog.hypernym_paths.first

      expect(path).to all(be_a(Words::Synset))
      expect(path.map(&:words).first).to eq %w[entity]
      expect(path.last.synset_id).to eq dog.synset_id
    end

    it "answers the sense itself as the one path of a sense that hangs from nothing" do
      entity = words.synset("n00001740")

      expect(paths_of(entity)).to eq [%w[n00001740]]
      expect(entity.min_depth).to eq 0
      expect(entity.max_depth).to eq 0
    end

    it "answers the one path of a sense whose parents all climb the same way" do
      expect(paths_of(words.synset("n02139199"))).to eq [
        %w[n00001740 n00001930 n00002684 n00003553 n00004258 n00004475 n00015388 n01466257 n01471682
           n01861778 n01886756 n02139199]
      ]
      expect(words.synset("n02139199").min_depth).to eq 11
      expect(words.synset("n02139199").max_depth).to eq 11
    end

    it "climbs a verb through the verbs its line names" do
      chase = words.synset("v02001858")

      expect(paths_of(chase)).to eq [%w[v01835496 v02000868 v02001858]]
      expect(chase.min_depth).to eq 2
      expect(chase.max_depth).to eq 2
    end

    it "climbs another verb from its own root" do
      mouse = words.synset("v01212115")

      expect(paths_of(mouse)).to eq [%w[v01206218 v01210737 v01211699 v01212115]]
      expect(mouse.min_depth).to eq 3
      expect(mouse.max_depth).to eq 3
    end

    it "answers the lowest common hypernyms of two senses, sorted by id" do
      dog = words.synset("n02084071")

      expect(dog.lowest_common_hypernyms(words.synset("n02139199")).map(&:synset_id)).to eq %w[n01886756]
      expect(dog.lowest_common_hypernyms(words.synset("n02330245")).map(&:synset_id)).to eq %w[n01886756]
      expect(dog.lowest_common_hypernyms(dog).map(&:synset_id)).to eq %w[n02084071]
      expect(dog.lowest_common_hypernyms(words.synset("n00001740")).map(&:synset_id)).to eq %w[n00001740]
    end

    it "answers the shortest path distance between two senses" do
      dog = words.synset("n02084071")

      expect(dog.shortest_path_distance(words.synset("n02139199"))).to eq 4
      expect(dog.shortest_path_distance(words.synset("n02330245"))).to eq 5
      expect(dog.shortest_path_distance(dog)).to eq 0
      expect(dog.shortest_path_distance(words.synset("n00001740"))).to eq 8
    end

    it "answers no lowest common hypernym and no distance for senses that share no root" do
      chase = words.synset("v02001858")
      mouse = words.synset("v01212115")

      expect(chase.lowest_common_hypernyms(mouse)).to eq []
      expect(chase.shortest_path_distance(mouse)).to be_nil
      expect(chase.lowest_common_hypernyms(words.synset("n02084071"))).to eq []
      expect(chase.shortest_path_distance(words.synset("n02084071"))).to be_nil
    end

    it "answers no parent for a satellite adjective, which hangs from a head rather than a hypernym" do
      satallite = words.synset("a02074929")

      expect(paths_of(satallite)).to eq [%w[a02074929]]
      expect(satallite.min_depth).to eq 0
      expect(satallite.max_depth).to eq 0
    end

    it "answers the roots a sense climbs to, and the closure of its hypernym pointers" do
      dog = words.synset("n02084071")

      expect(dog.root_hypernyms.map(&:synset_id)).to eq %w[n00001740]
      expect(dog.closure(:hypernym).map(&:synset_id)).to eq %w[n02083346 n01317541 n02075296 n00015388
                                                               n01886756 n00004475 n01861778 n00004258
                                                               n01471682 n00003553 n01466257 n00002684
                                                               n00001930 n00001740]
    end

    it "answers the sense itself as the one root of a sense that hangs from nothing, and no closure" do
      entity = words.synset("n00001740")

      expect(entity.root_hypernyms.map(&:synset_id)).to eq %w[n00001740]
      expect(entity.closure(:hypernym)).to eq []
    end

    it "answers the closure of a verb's hypernym pointers nearest first" do
      chase = words.synset("v02001858")

      expect(chase.root_hypernyms.map(&:synset_id)).to eq %w[v01835496]
      expect(chase.closure(:hypernym).map(&:synset_id)).to eq %w[v02000868 v01835496]
    end

    it "answers a satellite adjective as its own root, and no closure" do
      satallite = words.synset("a02074929")

      expect(satallite.root_hypernyms.map(&:synset_id)).to eq %w[a02074929]
      expect(satallite.closure(:hypernym)).to eq []
    end

    it "answers senses as the paths and the depths do" do
      dog = words.synset("n02084071")

      expect(dog.root_hypernyms).to all(be_a(Words::Synset))
      expect(dog.closure(:hypernym)).to all(be_a(Words::Synset))
    end

    it "raises ArgumentError naming a relation the dictionary has no name for" do
      expect { words.synset("n02084071").closure(:no_such_relation) }
        .to raise_error(ArgumentError, /no relation is named :no_such_relation/)
    end
  end

  describe "over a dictionary whose hypernym pointers hold a cycle" do
    let(:dictionary) { CyclicDictionary.for_examples }
    let(:words) { Words::Wordnet.new(:pure, dictionary) }

    after { words.close! }

    it "refuses the paths, naming the sense the climb met again" do
      expect { words.synset(CyclicDictionary::FIRST_ID).hypernym_paths }
        .to raise_error(Words::BadWordnetDataset, /the climb met n00000000 again/)
    end

    it "refuses the depths, naming the sense the climb met again" do
      %i[min_depth max_depth].each do |depth|
        expect { words.synset(CyclicDictionary::FIRST_ID).public_send(depth) }
          .to raise_error(Words::BadWordnetDataset, /the climb met n00000000 again/)
      end
    end

    # The second of the pair sits where the first line ends, which is the offset its id names: a
    # climb from it reads both senses, and meets the second of them again on the way round.
    it "refuses a climb from the second of the pair, naming the sense it met again" do
      expect { words.synset(CyclicDictionary.second_id).hypernym_paths }
        .to raise_error(Words::BadWordnetDataset, /the climb met #{CyclicDictionary.second_id} again/)
    end

    # A sense inside the cycle hangs from no root, so its depth is unknown and it ranks below no
    # other common hypernym: NLTK answers no lowest common hypernym. The walk that measures the
    # distance does not need a root, and meets each sense once.
    it "answers no lowest common hypernym and no distance for a sense inside a cycle, with itself" do
      [CyclicDictionary::FIRST_ID, CyclicDictionary.second_id].each do |id|
        synset = words.synset(id)

        expect(synset.lowest_common_hypernyms(synset)).to eq []
        expect(synset.shortest_path_distance(synset)).to eq 0
      end
    end

    # Neither of the pair hangs from a root, since each names the other, so the roots are none. The
    # closure stops when it meets the sense it started from, and answers the other of the pair.
    it "answers the other sense as the closure of either, and no root, without raising" do
      [CyclicDictionary::FIRST_ID, CyclicDictionary.second_id].each do |id|
        synset = words.synset(id)

        expect(synset.closure(:hypernym).map(&:synset_id)).to eq [other_of(id)]
        expect(synset.root_hypernyms).to eq []
      end
    end

    # The id of the sense the other of a pair points at.
    def other_of(id)
      id == CyclicDictionary::FIRST_ID ? CyclicDictionary.second_id : CyclicDictionary::FIRST_ID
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

    # An instance climbs through the class it is an instance of, which its line names with `@i`.
    it "climbs an instance through the classes that hold it" do
      london = words.synset("n11137748")

      expect(paths_of(london)).to eq [
        %w[n00001740 n00001930 n00002684 n00003553 n00004258 n00004475 n00007846 n09610660 n10794014
           n11137748],
        %w[n00001740 n00001930 n00007347 n00007846 n09610660 n10794014 n11137748]
      ]
      expect(london.min_depth).to eq 6
      expect(london.max_depth).to eq 9
    end

    # `restrain` and `inhibit` are each other's hypernym, and sixty verb senses climb into that loop.
    it "refuses a climb that meets a sense it has already met, and one that climbs into it" do
      %i[hypernym_paths min_depth max_depth].each do |walk|
        expect { words.synset("v02422663").public_send(walk) }
          .to raise_error(Words::BadWordnetDataset, /the climb met v02422663 again/)
      end
      expect { words.synset("v00004492").hypernym_paths }
        .to raise_error(Words::BadWordnetDataset, /the climb met v02422663 again/)
    end

    it "answers the lowest common hypernym and the distance between a dog and a cat" do
      dog = words.synset("n02084071")
      cat = words.synset("n02121620")

      expect(dog.lowest_common_hypernyms(cat).map(&:synset_id)).to eq %w[n02075296]
      expect(dog.shortest_path_distance(cat)).to eq 4
    end

    it "answers no lowest common hypernym for a sense inside a cycle" do
      expect(words.synset("v02422663").lowest_common_hypernyms(words.synset("v02423762"))).to eq []
    end

    # Jack London is an instance, and his parent is named with `@i`, so the hypernym closure stops
    # at him and the instance hypernym closure climbs through the class he is an instance of.
    it "answers the closure of an instance's hypernym and instance hypernym pointers" do
      london = words.synset("n11137748")

      expect(london.closure(:hypernym)).to eq []
      expect(london.closure(:instance_hypernym).map(&:synset_id)).to eq %w[n10794014]
    end

    # `restrain` and `inhibit` name each other, so the closure follows the loop once and the roots,
    # which never leave it, are none.
    it "answers the closure of a cycle and no root, without raising" do
      restrain = words.synset("v02422663")

      expect(restrain.closure(:hypernym).map(&:synset_id)).to eq %w[v02423762]
      expect(restrain.root_hypernyms).to eq []
      expect(words.synset("v00004492").closure(:hypernym).map(&:synset_id)).to eq %w[v02422663 v02423762]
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

    # The dog climbs two ways through canine and two through domestic animal, at the edition's own
    # offsets. The paths are answered in the order the data line writes the parents, and this release
    # writes canine before domestic animal, so the four are compared as the paths themselves rather
    # than in the order they are answered in.
    it "answers every path down from a root to a dog, and its depths" do
      dog = words.synset("n01686848")

      expect(paths_of(dog).sort).to eq [
        %w[n00001740 n00001930 n00002702 n00003589 n00004294 n00004511 n00009618 n01363825 n01366297
           n01572867 n01581434 n01681586 n01686331 n01686848],
        %w[n00001740 n00001930 n00007604 n00004511 n00009618 n01363825 n01366297 n01572867 n01581434
           n01681586 n01686331 n01686848],
        %w[n00001740 n00001930 n00002702 n00003589 n00004294 n00004511 n00009618 n01281412 n01686848],
        %w[n00001740 n00001930 n00007604 n00004511 n00009618 n01281412 n01686848]
      ].sort
      expect(dog.min_depth).to eq 6
      expect(dog.max_depth).to eq 13
    end

    it "answers the lowest common hypernym of a dog and a cat" do
      expect(words.synset("n01686848").lowest_common_hypernyms(words.synset("n01721969")).map(&:synset_id))
        .to eq %w[n01681586]
    end

    it "answers the closure of a dog's hypernym pointers, and its root" do
      dog = words.synset("n01686848")

      expect(dog.closure(:hypernym).map(&:synset_id).size).to eq 15
      expect(dog.root_hypernyms.map(&:synset_id)).to eq %w[n00001740]
    end
  end
end
