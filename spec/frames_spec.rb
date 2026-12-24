# frozen_string_literal: true

# The sentence frames a verb takes: the frame numbers the whole sense takes, and those one of its
# lemmas takes alone, then the sentence each number stands for, which is WordNet's own table rather
# than the dictionary's files.
RSpec.describe "the sentence frames of a verb" do
  let(:fixture) { PaddedDictionary.for_fixture }
  let(:words) { Words::Wordnet.new(:pure, fixture) }

  after { words.close! }

  # Appends a verb line of ten lemmas whose one frame belongs to the tenth, to a copy of the
  # fixture laid out at the offsets its synsets name. The line is written as bytes, since a sense
  # is found by seeking to the byte offset its id names.
  #
  # @param [String] directory The directory the copy is written in.
  # @return [String] The id of the sense the line holds.
  def append_ten_lemma_line(directory)

    FileUtils.cp_r("#{PaddedDictionary.for_fixture}/.", directory)
    path = File.join(directory, "data.verb")
    offset = File.size(path)
    lemmas = (1..10).map { |place| "word#{place} 0" }.join(" ")
    line = "#{format('%08d', offset)} 29 v 0a #{lemmas} 00 01 + 08 0a | a sense of ten lemmas\n"

    File.open(path, "ab") { |file| file.write(line) }

    format("v%08d", offset)

  end

  describe "on the fixture dictionary" do
    it "holds WordNet's table of thirty-five frames, numbered from one" do
      expect(Words::Frames::FRAME_SENTENCES.length).to eq 35
      expect(Words::Frames::FRAME_SENTENCES.first).to eq "Something ----s"
      expect(Words::Frames::FRAME_SENTENCES.last).to eq "Something ----s INFINITIVE"
    end

    it "answers the frames the whole sense takes, in the order the line writes them" do
      chase = words.synset("v02001858")

      expect(chase.frame_ids).to eq [8, 9, 10]
    end

    # A lemma's frames are the sense's own and its own, so every lemma of the sense answers the same
    # three here. A lemma is matched as a sense key's lemma is: in any case, and with spaces for the
    # underscores the data file writes.
    it "answers the frames of a lemma in any case and with spaces for underscores" do
      chase = words.synset("v02001858")

      expect(chase.frame_ids("dog")).to eq [8, 9, 10]
      expect(chase.frame_ids("Go After")).to eq [8, 9, 10]
    end

    it "answers nil for a lemma the sense does not hold" do
      expect(words.synset("v02001858").frame_ids("nonexistent")).to be_nil
    end

    it "answers the one frame a verb's line names" do
      expect(words.synset("v01212115").frame_ids).to eq [2]
    end

    it "answers a lemma's frames where the line names one for every lemma" do
      sneak = words.synset("v01911888")

      expect(sneak.frame_ids).to eq [22]
      expect(sneak.frame_ids("mouse")).to eq [22]
    end

    it "answers no frame for a sense that is not a verb, with or without a lemma it holds" do
      dog = words.synset("n02084071")

      expect(dog.frame_ids).to eq []
      expect(dog.frame_ids("dog")).to eq []
      expect(dog.frames).to eq []
      expect(dog.frames("dog")).to eq []
    end

    # The sentence each frame number stands for is WordNet's own, with `----s` left in place of
    # the verb for a caller to inflect.
    it "answers the sentences the frame numbers stand for" do
      expect(words.synset("v02001858").frames)
        .to eq ["Somebody ----s something", "Somebody ----s somebody", "Something ----s somebody"]
      expect(words.synset("v01212115").frames).to eq ["Somebody ----s"]
      expect(words.synset("v01911888").frames("mouse")).to eq ["Somebody ----s PP"]
    end

    it "answers nil sentences for a lemma the sense does not hold" do
      expect(words.synset("v02001858").frames("nonexistent")).to be_nil
    end

    # A verb line writes the frame's lemma as a hexadecimal place, counting from one, so `0a` names
    # the tenth lemma.
    it "gives a frame its own lemma alone" do
      Dir.mktmpdir("words-lemma-frame") do |directory|
        id = append_ten_lemma_line(directory)
        held = Words::Wordnet.new(:pure, directory)

        begin
          sense = held.synset(id)

          expect(sense.frame_ids).to eq []
          expect(sense.frame_ids("word10")).to eq [8]
          expect(sense.frame_ids("word1")).to eq []
          expect(sense.frame_ids("word9")).to eq []
        ensure
          held.close!
        end
      end
    end
  end

  # The frames are kept beside the hash a sense prints rather than inside it, and what a sense
  # answers for its line is unchanged.
  describe "what a sense answers besides its frames" do
    it "prints the same line for every part of speech after its frames are read" do
      %w[n02084071 v02001858 a02074929 r00105603].each do |id|
        sense = words.synset(id)
        before = sense.inspect
        sense.frame_ids

        expect(sense.inspect).to eq before
        expect(sense.inspect).to eq words.wordnet_connection.synset(id).inspect
      end
    end
  end

  describe "on Princeton WordNet 3.0", :slow do
    let(:dataset) { RSpec.configuration.wordnet_dataset }
    let(:held) { Words::Wordnet.new(:pure, dataset) }

    before do
      skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
      skip "this dictionary is not Princeton WordNet 3.0" unless held.wordnet_connection.edition == :princeton_30
    end

    after { held.close! if dataset }

    it "answers a synset's frames and a lemma's own beside them" do
      stretch = held.synset("v00027268")

      expect(stretch.frame_ids).to eq [8]
      expect(stretch.frame_ids("stretch")).to eq [8, 2]
      expect(stretch.frame_ids("extend")).to eq [8]
    end

    it "answers the frames a line names in its own order" do
      expect(held.synset("v02199590").frame_ids).to eq [14, 15]
    end

    it "answers the frames of a sense whose lemmas differ" do
      overdress = held.synset("v00044149")

      expect(overdress.frame_ids).to eq [9]
      expect(overdress.frame_ids("overdress")).to eq [9, 2]
      expect(overdress.frame_ids("fig out")).to eq [9]
    end
  end

  describe "on Open English WordNet 2025", :slow do
    let(:dataset) { RSpec.configuration.oewn_dataset }
    let(:held) { Words::Wordnet.new(:pure, dataset) }

    before do
      skip "no Open English WordNet dictionary: set WORDS_OEWN" unless dataset
      skip "this dictionary is not Open English WordNet 2025" unless held.wordnet_connection.edition == :oewn_2025
    end

    after { held.close! if dataset }

    it "keeps the order the line writes the frames in" do
      expect(held.synset("v02063603").frame_ids).to eq [9, 10, 8]
      expect(held.synset("v02841269").frame_ids).to eq [11, 3]
    end
  end
end
