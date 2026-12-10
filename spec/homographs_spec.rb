# frozen_string_literal: true

# A word's count is the counts of its senses added up, and an edition's index files list a synset
# once for each sense of the word inside it: a word with two senses in one synset repeats the
# offset, and the lookup keeps both, because they are two senses. Open English WordNet 2025 has 47
# such entries and two of their words are counted, so a count taken once per listing answers
# `utopian` as 34 where the dictionary tagged it 17 times.
RSpec.describe Words::Homographs do
  around do |example|
    Dir.mktmpdir("words-senses") do |directory|
      FileUtils.cp_r("#{PaddedDictionary.for_fixture}/.", directory)
      # `beast` has two senses in one synset, which the dictionary's own index counts 4 and 3, and
      # the index files list that synset twice because it holds both.
      File.open(File.join(directory, "index.noun"), "a") do |file|
        file.write("beast n 2 1 @ 2 7 00015388 00015388  \n")
      end
      File.open(File.join(directory, "index.sense"), "a") do |file|
        file.write("beast%1:03:01:: 00015388 2 3\n")
      end

      words = Words::Wordnet.new(:pure, directory)
      @frequency = words.find("beast").frequency
      @senses = words.find("beast").size
      words.close!
      example.run
    end
  end

  # The size stays 2: the repeated offset is two senses, and a fix that dropped one of them would
  # answer the count of one sense rather than the count of the word.
  it "counts each sense of a word once, however many times the index lists its synset" do
    expect(@senses).to eq 2
    expect(@frequency).to eq 7
  end
end
