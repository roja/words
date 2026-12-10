# frozen_string_literal: true

require "json"

# The whole lexicon, against an outside reader: every sense of the dictionary and every lemma its
# index names, compared with what NLTK 3.10.4's `WordNetCorpusReader` answered over the same files,
# every sense's relations, and every sense's count against a reading of the dictionary's own
# `index.sense`.
# The reader's answers are recorded as a digest of each block of them, one file to a block
# (`spec/support/lexicon.rb`, and `spec/support/record_lexicon.py` to record them again), so a
# disagreement names the block and the senses it is in rather than only that something differs.
#
# It is the nightly tier: a hundred thousand senses and a hundred and fifty thousand lemmas take
# seventeen minutes twenty-eight seconds over the three copies on CI's runner, of which the copy a
# user installs is five minutes ten seconds, and a dictionary changes only when the edition does.
#
# The data gem's copy of Open English WordNet 2025 is compared too, against a recording of that copy:
# a user reads the copy the gem installs rather than the release's own files, and the two answer a
# different count for 34,767 senses, because the copy leaves every count of its index at zero and
# carries them in a `cntlist` beside it.
#
# The recorder that writes those answers is tested in the gate, over a fixture dictionary, by
# `spec/recorder_spec.rb`: a fault in it would otherwise be reported here as the gem's.
RSpec.describe "the whole lexicon, against an outside reader", :nightly do
  [
    ["princeton-3.0", "wordnet_dataset", "WORDS_WORDNET", "release"],
    ["oewn-2025", "oewn_dataset", "WORDS_OEWN", "release"],
    ["oewn-2025", "datagem_dataset", "WORDS_DATAGEM", "data-gem"]
  ].each do |edition, setting, variable, which_copy|
    describe(which_copy == "release" ? "on #{edition}" : "on the data gem's copy of #{edition}") do
      let(:dataset) { RSpec.configuration.public_send(setting) }
      # Which copy of the edition this group compares: the release's own files, or the copy a data gem
      # installs. It is a `let` rather than the loop's own name because a `def` in a group is not a
      # closure and could not read that name.
      let(:copy) { which_copy }
      # The answers recorded for one block, as the recorder wrote them: the edition, the copy of that
      # edition, the reader, how many answers the block holds, how many of them one digest covers,
      # and the digests. The release's files answer to the edition's own name.
      let(:recording) do
        lambda do |block|
          name = copy == "release" ? "#{block}-#{edition}" : "#{block}-#{edition}-#{copy}"
          JSON.parse(File.read(File.expand_path("fixtures/golden/lexicon-#{name}.json", __dir__)))
        end
      end

      before do
        skip "no #{edition} dictionary: set #{variable} to a directory of data files" unless dataset
      end

      # The two count blocks compare a dictionary with a recording of one copy of the edition, so the
      # dictionary has to be that copy. The release of Open English WordNet 2025 writes a count of
      # zero against every sense of its index and carries none; the data gem's copy of it carries
      # 34,767 of them in a `cntlist` beside the index. Comparing either with the other's recording
      # would report the copy as a hundred thousand wrong answers, so a dictionary that is not the
      # copy recorded is refused and named. The senses, lemmas, forms and relations blocks read no
      # count and answer the same over either copy, so only the two that do are held to this.
      def refuse_a_copy_the_recording_was_not_made_over
        key, count = EditionCopy.counts_outside_the_index(dataset)
        return if (key.nil? ? "release" : "data-gem") == copy

        raise copy_not_recorded(key, count)
      end

      # What to say about a dictionary that is not the copy recorded: which copy it is, and which copy
      # this recording is of.
      def copy_not_recorded(key, count)
        if key.nil?
          "#{variable} names a copy that holds its own counts, and this recording is of the data " \
            "gem's copy of #{edition}, which keeps every count outside its index. Point #{variable} " \
            "at that copy, or read the release's recording instead."
        else
          "#{variable} names a copy whose counts are outside its index: #{key} is counted #{count} " \
            "in the cntlist beside it and 0 in index.sense. This recording is of the #{edition} " \
            "release, whose counts are its index's; the data gem's copy has a recording of its own, " \
            "and spec/frequency_lookup_spec.rb compares the counts of its words."
        end
      end

      # A block names the reader it was made with, the edition it was made over and the copy of that
      # edition, so a block recorded from another reader, over another edition or over the other copy
      # cannot stand in for this one's. A block that names no copy was recorded before the recorder
      # took one, and is of its edition's release.
      it "was recorded from the reader of this edition, over this copy of it" do
        %w[senses lemmas forms counts frequencies relations].each do |block|
          expect(recording.call(block)).to include("edition" => edition, "reader" => Lexicon::READER)
          expect(recording.call(block).fetch("copy", "release")).to eq copy
        end
      end

      it "answers every sense as the reader answers it" do
        words = Words::Wordnet.new(:pure, dataset)
        recorded = recording.call("senses")
        lines = Lexicon.synset_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded, lines, label: "sense")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end

      # Every lemma the index names, by the senses a lookup of it answers: the reader is asked the
      # same question, with its morphology on, so a word that is an inflection of another answers
      # both. How often a word was tagged is not part of the line: one word may be reached through
      # more than one base form, and which count such a word is given is a rule of the dictionary's
      # rather than a reading of its files.
      it "answers every lemma as the reader answers it" do
        words = Words::Wordnet.new(:pure, dataset)
        recorded = recording.call("lemmas")
        lines = Lexicon.lemma_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded, lines, label: "lemma")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end

      # Every form the four exception lists name, by the base each part of speech went to and the
      # senses a lookup of the form answers. The lemma block asks only after the words the index
      # files name, and a form the index does not name is asked after nowhere else: this is the
      # whole of the evidence that `find("mice")` reaches `mouse` for more than the 25 irregular
      # forms a word list holds.
      it "answers every form the exception lists name as the reader answers it" do
        words = Words::Wordnet.new(:pure, dataset)
        recorded = recording.call("forms")
        lines = Lexicon.form_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded, lines, label: "form")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end

      # Every lemma the index names, by how often the dictionary's own count list says it was tagged:
      # one line a lemma, the counts of its senses added up, and nothing where no sense was counted.
      # A word reached through another base form is given the base form's counts in the part of
      # speech it was reached for, since the count hangs from the sense key and the sense is the
      # base's: 861 lemmas of Princeton 3.0's index and 628 of Open English WordNet 2025's are also
      # forms the exception lists name, and those are the lemmas the rule changes.
      it "counts every lemma as the dictionary's own counts give it" do
        refuse_a_copy_the_recording_was_not_made_over
        words = Words::Wordnet.new(:pure, dataset)
        recorded = recording.call("frequencies")
        lines = Lexicon.lemma_count_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded, lines, label: "frequency")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end

      # Every sense's relations, each named as the reader names it and answered by the sense it
      # points at: a pointer read from the wrong column, or one whose target no longer names the
      # sense the file gave it, is a disagreement here and nowhere else in the tier. A pointer that
      # holds between words is recorded by the two senses it joins, since the two readers give such
      # a pointer to a word differently, and a word only one of them can name would read as a
      # disagreement about the dictionary. A participle of a verb is left out: the reader has no
      # answer for that pointer, so nothing here could compare it.
      it "names every sense's relations as the reader names them" do
        words = Words::Wordnet.new(:pure, dataset)
        recorded = recording.call("relations")
        lines = Lexicon.relation_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded, lines, label: "relation")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['digests'].length} " \
                                 "disagree with #{recorded['reader']} on #{recorded['edition']}:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end

      # How often every sense was tagged, against a reading of the dictionary's own `index.sense`:
      # the file names each sense with the count it holds, and a sense's count is those of its
      # senses added up. It is the whole index rather than a word list, and it is the reading that
      # is compared here: which count a word is given when it is reached through another base form
      # stays with `spec/frequency_lookup_spec.rb` and the words it records.
      it "counts every sense as the dictionary's own index counts it" do
        refuse_a_copy_the_recording_was_not_made_over
        words = Words::Wordnet.new(:pure, dataset)
        recorded = recording.call("counts")
        lines = Lexicon.count_lines(words, dataset).to_a
        disagreements = Lexicon.differences(recorded, lines, label: "count")

        expect(disagreements).to be_empty,
                                 "#{disagreements.length} block(s) of #{recorded['digests'].length} " \
                                 "disagree with #{recorded['edition']}'s own index.sense:\n" \
                                 "#{disagreements.first(20).join("\n")}"
      ensure
        words&.close!
      end
    end
  end
end
