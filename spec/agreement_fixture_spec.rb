# frozen_string_literal: true

require "json"

# The reader each golden names, checked against the answers in the same file.
#
# A golden says which instrument produced it, and two readers differing only in their morphology
# answer differently: with it on, `geese` reaches the senses of `goose`, and with it off no index
# file lists `geese` at all, so the term reads as absent. The line is derived when the file is
# recorded, so this checks that the file does not describe a reader other than the one that wrote
# it. No dictionary and no outside reader are needed: the answers are the evidence.
RSpec.describe "the reader a golden names" do
  { "princeton-3.0" => "agreement-princeton-3.0", "oewn-2025" => "agreement-oewn-2025" }.each do |edition, name|
    describe "on #{edition}" do
      let(:golden) { JSON.parse(File.read(File.expand_path("fixtures/golden/#{name}.json", __dir__))) }

      # The terms answered by senses that do not name the term itself: `aardwolves` answered by
      # `aardwolf`. Only a reader with its morphology on finds those, so they are what the file's
      # own answers say about the reader, whatever its reader line claims.
      let(:base_form_terms) do
        golden.fetch("terms").filter_map do |term, answer|
          next if answer["absent"]

          lemmas = answer.fetch("senses").flat_map { |sense| sense.fetch("lemmas") }
          term unless lemmas.map { |lemma| lemma.downcase.tr(" ", "_") }.include?(term.downcase.tr(" ", "_"))
        end
      end

      it "records the morphology setting its own answers show" do
        shown = base_form_terms.empty? ? "off" : "on"
        evidence = "#{base_form_terms.length} terms, such as #{base_form_terms.first.inspect}, are answered " \
                   "through a base form, so the reader had its morphology on, where the file records " \
                   "#{golden['reader'].inspect}"

        expect(golden["reader"]).to match(/morphology (on|off)\z/),
                                    "the reader line names no morphology setting: #{golden['reader'].inspect}"
        expect(golden["reader"]).to end_with("morphology #{shown}"), evidence
      end
    end
  end
end
