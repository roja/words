# frozen_string_literal: true

# Every sense key of every copy read back through Words::Wordnet#sense: the keys a dictionary writes
# in its own sense index, and the keys the gem builds for every synset it holds.
#
# `spec/sense_lookup_spec.rb` reads a handful of real keys of the release editions and the whole of
# the fixture's index; this reads every line of every copy the nightly tier opens. A key the index
# writes but the gem cannot read back would send a program that stores keys, as the sense-annotated
# corpora do, to the wrong sense or to none, and no small sample is likely to hold one.
#
# The copies are the ones the nightly tier reads: Princeton WordNet 3.0's release, Open English
# WordNet 2025's release, the data gem's copy of the edition it carries, and Open English WordNet
# 2026 where a machine has it. Each walk reads the data files line by line rather than building the
# dictionary in memory, so a copy costs its index lines and little more, and a copy whose edition
# the variable does not name is skipped with that said rather than compared with another's figures.
#
# The counts are the editions' own, with no tolerance: an index of another length is another
# edition, and the keys it holds are worth failing over.
RSpec.describe "every sense key read back", :nightly do
  # Each copy the tier reads, the setting that names its directory, the variable a person sets, and
  # the edition or editions the copy may hold: the data gem carries whichever edition it publishes,
  # and the nightly reads the copy a user installs rather than one built here.
  copies = [
    { label: "Princeton WordNet 3.0", setting: :wordnet_dataset, variable: "WORDS_WORDNET",
      editions: %i[princeton_30] },
    { label: "Open English WordNet 2025", setting: :oewn_dataset, variable: "WORDS_OEWN",
      editions: %i[oewn_2025] },
    { label: "the data gem's copy", setting: :datagem_dataset, variable: "WORDS_DATAGEM",
      editions: %i[oewn_2025 oewn_2026] },
    { label: "Open English WordNet 2026", setting: :oewn2026_dataset, variable: "WORDS_OEWN_2026",
      editions: %i[oewn_2026] }
  ]

  # The eight keys of Princeton WordNet 3.0 that no line of its index holds. The data line gives
  # each lemma another lexical id than `index.sense` does, so the key the gem builds for the sense
  # is not the key the index writes, and the reference reader, NLTK 3.10.4, answers nil for them
  # too. They are named here so that one turning up elsewhere fails, and so that one of these
  # starting to resolve fails as well: both would be a change in what a key means.
  keys_the_index_numbers_another_way = %w[
    ddc%1:06:01:: ddi%1:06:01:: earth%1:15:01:: earth%1:17:02::
    moon%1:17:03:: sun%1:17:02:: kb%1:23:01:: kb%1:23:03::
  ]

  copies.each do |copy|
    describe "on #{copy[:label]}" do
      let(:dataset) { RSpec.configuration.public_send(copy[:setting]) }
      # The edition the copy holds, read from the notice at the head of its index files, which is a
      # few lines rather than the dictionary.
      let(:edition) { dataset && Words::Edition.of(dataset) }
      let(:held) { Words::Wordnet.new(:pure, dataset) }

      before do
        skip "no dictionary for #{copy[:label]}: set #{copy[:variable]} to a directory of data files" \
          unless dataset
        unless copy[:editions].include?(edition)
          skip "#{copy[:variable]} names #{Words::Edition.name_of(edition)}, and this example reads " \
               "#{copy[:editions].map { |each| Words::Edition.name_of(each) }.join(' or ')}"
        end
      end

      after { held.close! if dataset }

      # How many lines of `index.sense` each edition writes, which an index of that edition has and
      # an index of another edition does not.
      def index_line_count(edition)
        { princeton_30: 206_941, oewn_2025: 185_129, oewn_2026: 185_181 }.fetch(edition)
      end

      # The id the line of a sense index names: the letter of the part of speech the key's type
      # digit names, and the offset the line gives.
      def synset_id_of_line(line)
        key, offset, = line.split(" ")
        letter = Words::SenseIndex::LETTER_OF.fetch(Words::SenseIndex.pos_of(key))
        "#{letter}#{format('%08d', offset.to_i)}"
      end

      # The id of a data file's line, or nil for the licence the file begins with and for a line
      # that does not begin with an offset. A line reads <offset> <lexical file> <type> ..., and
      # the type is the letter a lookup answers the sense under.
      def synset_id_of_data_line(line)
        return nil unless line.match?(/\A\d{8} /)

        offset, _lexical_file, rest = line.split(" ", 3)
        "#{rest[0]}#{offset}"
      end

      # The failures as the lines a report gives them: the key, the sense it should answer and the
      # sense it answered.
      def disagreements(lines)
        lines.first(10).map do |key, wanted, answered|
          "#{key} should answer #{wanted} and answered #{answered.inspect}"
        end
      end

      # Every line of the copy's own sense index names a sense, and the gem answers it as the line
      # names it: by the offset the line gives, read in the part of speech the key's type digit
      # names. The count is the edition's own, since the lines read are the lines the edition
      # writes.
      it "answers the synset every line of its sense index names" do
        lines_read = 0
        failures = []

        File.foreach(File.join(dataset, "index.sense"), mode: "rb") do |line|
          key = line[/\A\S+/]
          next if key.nil?

          lines_read += 1
          answered = held.sense(key)&.synset_id
          wanted = synset_id_of_line(line)
          failures << [key, wanted, answered] unless answered == wanted
        end

        expect(lines_read).to eq(index_line_count(edition))
        expect(failures).to be_empty,
                            "#{failures.length} of #{lines_read} lines of #{copy[:variable]}'s " \
                            "index.sense did not answer the synset they name:\n" \
                            "#{disagreements(failures).join("\n")}"
      end

      # Every key the gem builds for a sense reads back to the sense that wrote it. The keys are
      # taken from each synset in turn as the data files write the synsets, so the walk holds one
      # line at a time; a satellite adjective answers the adjective's id, which is the letter its
      # own file hangs it under, so the id the key is compared with is the one the index files use.
      #
      # On Princeton WordNet 3.0 exactly the eight keys named above answer nil, because the data
      # line gives those lemmas another lexical id than the index does. On every other copy every
      # key reads back. A key that answers nil anywhere else, and one of the eight that starts to
      # resolve, are both a fault.
      it "reads back every key a synset writes" do
        keys_written = 0
        failures = Hash.new { |hash, key| hash[key] = [] }

        Words::DictionaryIndex::POS.each do |part|
          path = File.join(dataset, "data.#{part}")
          next unless File.exist?(path)

          File.foreach(path, mode: "rb") do |line|
            id = synset_id_of_data_line(line)
            next if id.nil?

            held.synset(id).sense_keys.each do |key|
              keys_written += 1
              answered = held.sense(key)&.synset_id
              failures[key] << id unless answered == id.sub(/\As/, "a")
            end
          end
        end

        expected = edition == :princeton_30 ? keys_the_index_numbers_another_way : []
        expect(keys_written).to be_positive
        expect(failures.keys.sort).to eq(expected.sort),
                                      "#{failures.length} of #{keys_written} keys written on " \
                                      "#{copy[:variable]} did not read back to the sense that wrote " \
                                      "them, where #{expected.length} were expected to answer nil: " \
                                      "#{(failures.keys - expected).first(10).map do |key|
                                        "#{key} written by #{failures[key].first}"
                                      end.join(', ')}"
      end
    end
  end
end
