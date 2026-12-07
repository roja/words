# frozen_string_literal: true

require_relative "../words-data-oewn/build"

# The notice travels inside the gem, and a reader of it holds the unpacked edition rather than a
# program that counts what it carries: it says how far the counts reach, from the build that wrote
# them, so that a reader is not left to guess that a sense the carried counts do not reach answers
# none.
RSpec.describe "the notice the data gem travels with" do
  let(:notice) { Build.notice(senses: 185_129, carried: 34_767, without: 150_362) }

  it "says how many of the edition's senses carry a count, and what the rest answer" do
    expect(notice).to include("34,767 of the 185,129 senses carry one")
    expect(notice).to include("answers none, never zero")
  end

  it "credits both editions and their licences" do
    expect(notice).to include("Creative Commons Attribution")
    expect(notice).to include("Princeton WordNet 3.0, Copyright 2006 by Princeton University")
    expect(notice).to include("LICENSE-princeton")
  end

  # A build that carried no count at all writes a notice that says so, rather than one that reads as
  # though the counts were there.
  it "says none carry a count when none was carried" do
    expect(Build.notice(senses: 3, carried: 0, without: 3)).to include("0 of the 3 senses")
  end
end
