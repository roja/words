# frozen_string_literal: true

require "open3"

# Every file the library keeps is under lib/words/, so a `require "synset"` written for another
# gem's file cannot reach this one by accident. A program that required the old path keeps working
# and is told once where the file went, and each of those is asked in a process of its own: a
# warning is made once per process, and nothing required into this one can be loaded again.
RSpec.describe "the layout of the library" do
  LIB = File.expand_path("../lib", __dir__)
  MOVED = { "dictionary_index" => "Words::DictionaryIndex", "edition" => "Words::Edition",
            "homographs" => "Words::Homographs", "index_cache" => "Words::IndexCache",
            "morphology" => "Words::Morphology", "relation" => "Words::Relation",
            "sense_index" => "Words::SenseIndex", "synset" => "Words::Synset" }.freeze

  # Runs a program against this checkout's library, and answers what it wrote to each stream.
  def run_program(lines)
    Open3.capture3(RbConfig.ruby, "-I", LIB, "-e", lines.join("\n"))
  end

  it "loads from the path each file moved to, and says nothing" do
    script = MOVED.map { |name, constant| ["require \"words/#{name}\"", "puts #{constant}.name"] }
                 .flatten
    output, errors, status = run_program(script)

    expect(status).to be_success
    expect(output.split("\n")).to eq MOVED.values
    expect(errors).to be_empty
  end

  it "still loads for a program that required the name it used to sit at, and says where it went" do
    script = MOVED.map { |name, constant| ["require #{name.inspect}", "puts #{constant}.name"] }
                 .flatten
    output, errors, status = run_program(script)

    expect(status).to be_success
    expect(output.split("\n")).to eq MOVED.values
    MOVED.each_key do |name|
      expect(errors).to include("words: requiring \"#{name}\" loads")
      expect(errors).to include("words/#{name}")
    end
  end

  # A program may require the same file twice, as a loader of its own might, and the once in "told
  # once" is what keeps a warning out of a loop that runs a thousand times.
  it "says where a file went once, however often the old path is required" do
    script = ["require \"synset\"", "require \"synset\"", "$LOADED_FEATURES.delete_if { |f| f.include?(\"words/synset\") }",
              "require \"synset\""]
    _, errors, status = run_program(script)

    expect(status).to be_success
    expect(errors.scan("requiring \"synset\"").length).to eq 1
  end

  it "keeps the code of each file under lib/words/, and a shim no longer than the line it says" do
    MOVED.each_key do |name|
      path = File.join(LIB, "#{name}.rb")

      expect(File).to exist(path)
      expect(File.readlines(path).length).to be <= 12
      expect(File.readlines(path).join).to include("require_relative \"words/#{name}\"")
    end
    expect(Words::Synset.instance_method(:words).source_location.first).to end_with "lib/words/synset.rb"
    expect(Words::Homographs.instance_method(:synsets).source_location.first).to end_with "lib/words/homographs.rb"
  end
end
