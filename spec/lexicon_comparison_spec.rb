# frozen_string_literal: true

# The comparison behind the whole-lexicon claim is an instrument, so it is fed answers with a known
# fault and has to report it, and to report it against the right block: a comparison that passed
# everything would pass the claim too.
RSpec.describe Lexicon do
  # A recording of the lines given, in the shape the recorder writes: how many there are, how many
  # one digest covers, and the digest of each block.
  def recording(lines, size: 2)
    { "count" => lines.length, "block" => size, "digests" => described_class.digests(lines, size) }
  end

  let(:lines) do
    ["n00000001\ta rodent\tmouse\u001frat\tmouse%1:05:00::\t",
     "n00000002\ta pest\tpest\tpest%1:05:00::\ta pest ran"]
  end

  let(:relations) do
    ["n00000001\thypernyms:::n00000002\u001fhyponyms:::n00000003",
     "n00000002\tantonyms:::n00000004"]
  end

  it "reports no difference between an answer and itself" do
    expect(described_class.differences(recording(lines), lines)).to be_empty
  end

  it "reports the block a changed sense is in, and how many senses it holds" do
    changed = [lines.first, "n00000002\ta nuisance\tpest\tpest%1:05:00::\ta pest ran"]

    expect(described_class.differences(recording(lines), changed).join)
      .to match(/senses 1 of 1 differ: 2 of them, n00000001 to n00000002/)
  end

  it "reports a block of its own for each two senses, and the one that differs" do
    four = lines + ["n00000003\tone more\tone\tone%1:05:00::\t", "n00000004\tanother\ttwo\ttwo%1:05:00::\t"]
    changed = four.dup
    changed[2] = "n00000003\tones\tone\tone%1:05:00::\t"

    differences = described_class.differences(recording(four), changed)

    expect(differences.length).to eq 1
    expect(differences.first).to match(/senses 2 of 2 differ: 2 of them, n00000003 to n00000004/)
  end

  it "reports two recordings that hold a different number of answers" do
    expect(described_class.differences(recording(lines), lines.first(1)).join)
      .to match(/2 senses were recorded and 1 were answered/)
  end

  it "reports a changed lemma, naming the block it is in" do
    lemmas = ["mouse\tn02330245, n02330246\t14", "rat\tn02331000\t3"]
    changed = ["mouse\tn02330245, n02330246\t21", lemmas.last]

    expect(described_class.differences(recording(lemmas), changed, label: "lemma").join)
      .to match(/lemmas 1 of 1 differ: 2 of them, mouse to rat/)
  end

  # A count read from the wrong sense, or a sense no key counted answered as one of zero, is the
  # fault this block is for: the comparison has to name the block it is in rather than pass.
  it "reports a changed count, naming the block it is in" do
    counts = %W[n00001740\t11 v00001740\t25]
    changed = [counts.first, "v00001740\t"]

    expect(described_class.differences(recording(counts), changed, label: "count").join)
      .to match(/counts 1 of 1 differ: 2 of them, n00001740 to v00001740/)
  end

  # A sense as the relation line reads one: the relations it holds, each a type and the sense it
  # points at, and whether it holds between the two senses rather than between a word of each.
  def sense_holding(pairs)
    relations = pairs.map { |pair| relation(*pair) }
    double(relations: relations)
  end

  # A pointer of the kind the gem builds, for the naming test alone.
  def relation(type, id, semantic: true)
    double(relation_type: type, destination: double(synset_id: id), is_semantic?: semantic)
  end

  # A sense is written as one line, its pointers in the order of their names: the line the two
  # sides are compared by, built from what the gem answers for the sense.
  it "writes a sense's pointers as one line, in the order of their names" do
    expect(described_class.relation_line("n00000001", sense_holding([[:hypernym, "n00000002"],
                                                                     [:hyponym, "n00000003"]])))
      .to eq relations.first
    expect(described_class.relation_line("n00000002", sense_holding([]))).to eq "n00000002\t"
  end

  # A pointer that still holds but now points at another sense is the fault this block is for: the
  # comparison has to name it rather than pass, as it would for any answer it was never shown. The
  # two lines are written here rather than built, so that a line builder which answered nothing at
  # all could not make this pass.
  it "reports a relation that points at another sense, naming the block it is in" do
    changed = ["n00000001\thypernyms:::n00000009\u001fhyponyms:::n00000003", relations.last]

    expect(described_class.differences(recording(relations), changed, label: "relation").join)
      .to match(/relations 1 of 1 differ: 2 of them, n00000001 to n00000002/)
  end

  # A relation that has gone is a block that differs too, and a comparison of the entries it kept
  # would pass: the line carries the senses that hold the relation, not only the relations held.
  # Both lines are written here, as the one above is.
  it "reports a relation that has gone, naming the block it is in" do
    changed = ["n00000001\thypernyms:::n00000002", relations.last]

    expect(described_class.differences(recording(relations), changed, label: "relation").join)
      .to match(/relations 1 of 1 differ: 2 of them, n00000001 to n00000002/)
  end

  it "reports no difference between a block of relations and itself" do
    expect(described_class.differences(recording(relations), relations, label: "relation")).to be_empty
  end

  # The forms block names, for each form the exception lists hold, the base each part of speech went
  # to and the senses a lookup of it answers. A form whose base changed is the fault the base field
  # is for: its senses may be the same either way, so a comparison of the senses alone would pass
  # it, and the line is built here by the line builder so that one which dropped the base would
  # fail this too.
  it "reports a form whose base changed, naming the block it is in" do
    recorded = [form_answered_as("geese", { "n" => "goose" }, %w[n02331000]),
                form_answered_as("mice", { "n" => "mouse" }, %w[n02330245])]
    changed = [form_answered_as("geese", { "n" => "geese" }, %w[n02331000]), recorded.last]

    expect(described_class.differences(recording(recorded), changed, label: "form").join)
      .to match(/forms 1 of 1 differ: 2 of them, geese to mice/)
  end

  # A form the answers no longer hold is a block that differs too, and comparing the blocks a
  # recording holds would pass it: the forms are counted as well as digested.
  it "reports a form that has gone, naming the block it is in" do
    forms = [form_answered_as("geese", { "n" => "goose" }, %w[n02331000]),
             form_answered_as("mice", { "n" => "mouse" }, %w[n02330245])]

    expect(described_class.differences(recording(forms), forms.first(1), label: "form").join)
      .to match(/2 forms were recorded and 1 were answered/)
  end

  # The frequencies block holds a lemma and how often the dictionary's own count list says it was
  # tagged. A count that changed is the fault the second field is for, and one that has gone is a
  # line whose count field is empty: both leave the lemma in its place, so a comparison keyed on the
  # lemmas alone would pass them.
  it "reports a lemma whose count changed, naming the block it is in" do
    frequencies = %W[mouse\t14 rat\t3]

    expect(described_class.differences(recording(frequencies), ["mouse\t21", frequencies.last],
                                       label: "frequency").join)
      .to match(/frequencies 1 of 1 differ: 2 of them, mouse to rat/)
  end

  it "reports a lemma whose count has gone, naming the block it is in" do
    frequencies = %W[mouse\t14 rat\t3]

    expect(described_class.differences(recording(frequencies), [frequencies.first, "rat\t"],
                                       label: "frequency").join)
      .to match(/frequencies 1 of 1 differ: 2 of them, mouse to rat/)
  end

  # One form's answer as the gem gives it: the bases each part of speech went to, and the senses.
  def form_answered_as(form, lemmas, ids)
    described_class.form_line(double(find: double(lemmas: lemmas, synset_ids: ids)), form)
  end

  # A recording that holds one block fewer than the answers take would compare the blocks it does
  # hold and pass, so the blocks are counted as well as the answers.
  it "reports a recording that holds a different number of blocks" do
    four = relations + ["n00000003\tsimilar_tos:::a00000009", "n00000004\thypernyms:::n00000002"]
    recorded = recording(four)
    recorded["digests"] = recorded["digests"].first(1)

    expect(described_class.differences(recorded, four, label: "relation").join)
      .to match(/1 blocks were recorded and 2 were answered/)
  end

  # A pointer is named as the reader names it, since both sides are recorded by the reader's name,
  # and one the reader cannot answer is left out of the line rather than named differently.
  it "names a pointer as the reader names it, and leaves out the one it cannot answer" do
    expect(described_class.relation_entry(relation(:hypernym, "n00000002"))).to eq "hypernyms:::n00000002"
    expect(described_class.relation_entry(relation(:domain_of_synset_topic, "n00000002")))
      .to eq "topic_domains:::n00000002"
    expect(described_class.relation_entry(relation(:member_of_this_domain_usage, "n00000002")))
      .to eq "in_usage_domains:::n00000002"
    expect(described_class.relation_entry(relation(:participle_of_verb, "v00000002"))).to be_nil
  end

  # The reader shows a pointer the files write against a word of each sense on the lemma, and only
  # for the types it has an accessor for there. One of the other types, written that way, is a
  # pointer no answer can be compared with, so it is left out of the line: each edition's two
  # verb_group pointers that join the word "bear" of one sense to "bear" of another are the ones
  # found.
  it "leaves out a pointer the reader shows only between two senses, where the files write it against a word" do
    expect(described_class.relation_entry(relation(:verb_group, "v00000002"))).to eq "verb_groups:::v00000002"
    expect(described_class.relation_entry(relation(:verb_group, "v00000002", semantic: false))).to be_nil
    expect(described_class.relation_entry(relation(:hypernym, "n00000002", semantic: false))).to be_nil
    expect(described_class.relation_entry(relation(:antonym, "n00000002", semantic: false)))
      .to eq "antonyms:::n00000002"
  end

  # A pointer type the gem builds and this table does not name would be dropped from every line in
  # silence, which is why every type is named but the one the reader cannot be asked about.
  it "names every pointer type the gem builds, but the one the reader cannot answer" do
    unnamed = Words::Relation::SYMBOL_TO_RELATION.keys - Lexicon::RELATION_NAMES.keys

    expect(unnamed).to eq [:participle_of_verb]
  end

  # The index files list every adjective cluster under the adjectives' letter, so the sense a
  # pointer points at is named by that letter on both sides: the reader names a satellite
  # adjective with the data line's own letter, which would otherwise read as a disagreement about
  # every adjective in the dictionary.
  it "names a sense a pointer points at by the index files' letter" do
    expect(described_class.relation_entry(relation(:similar_to, "s00000002"))).to eq "similar_tos:::a00000002"
  end

  # The definition the two readers are compared by: both leave out the examples a gloss quotes,
  # neither keeps the punctuation that held them, and neither keeps the name the last of them was
  # quoted from. A quote the file left unpaired is where the definition ends, as it is in the gem.
  it "compares the definition with the examples it quotes taken out" do
    expect(described_class.definition("significant progress (especially in the phrase \"make a dent\")"))
      .to eq "significant progress (especially in the phrase )"
    expect(described_class.definition("a turn trying to get a hit; \"he was at bat\""))
      .to eq "a turn trying to get a hit"
    expect(described_class.definition("lacking in energy or will; \"passive\"- George Meredith"))
      .to eq "lacking in energy or will"
    expect(described_class.definition("having a toe or toes of a specified kind; five-toed\""))
      .to eq "having a toe or toes of a specified kind; five-toed"
  end

  # The id of a sense, as a data file writes it: the type letter and the offset it sits at. The
  # notice a file begins with names no sense.
  it "reads the id of a sense out of its line, and none out of the notice" do
    expect(described_class.sense_id_of("02139199 05 n 02 bat 0 chiropteran 0 001 @ 02083316 n 0000 | x\n"))
      .to eq "n02139199"
    expect(described_class.sense_id_of("  1 This software and database is being provided to you\n")).to be_nil
  end
end
