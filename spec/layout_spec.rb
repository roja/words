# frozen_string_literal: true

require "open3"

# Every file the library keeps is under lib/words/, so a `require "synset"` written for another
# gem's file cannot reach this one by accident. A program that required the old path keeps working
# and is told once where the file went, and each of those is asked in a process of its own: a
# warning is made once per process, and nothing required into this one can be loaded again.
RSpec.describe "the layout of the library" do
  # The files that moved, by the name they were required under, and the class each one defines.
  let(:moved) do
    { "dictionary_index" => "Words::DictionaryIndex", "edition" => "Words::Edition",
      "homographs" => "Words::Homographs", "index_cache" => "Words::IndexCache",
      "morphology" => "Words::Morphology", "relation" => "Words::Relation",
      "sense_index" => "Words::SenseIndex", "synset" => "Words::Synset" }
  end
  let(:lib) { File.expand_path("../lib", __dir__) }

  # Runs a program against this checkout's library, and answers what it wrote to each stream. It
  # runs outside the bundler: a bundler reads the gemspec again when it starts, and a warning it
  # makes about its own reading is not one this library made.
  def run_program(lines)
    Bundler.with_unbundled_env do
      Open3.capture3(RbConfig.ruby, "-I", lib, "-e", lines.join("\n"))
    end
  end

  # What a program prints for each file it loads: the class it asked for, in the order it asked.
  def printed(lines)
    moved.flat_map { |name, constant| lines.call(name) + ["puts #{constant}.name"] }
  end

  it "loads from the path each file moved to, and says nothing" do
    output, errors, status = run_program(printed(->(name) { ["require \"words/#{name}\""] }))

    expect(status).to be_success
    expect(output.split("\n")).to eq moved.values
    expect(errors).to be_empty
  end

  it "still loads for a program that required the name it used to sit at, and says where it went" do
    output, errors, status = run_program(printed(->(name) { ["require #{name.inspect}"] }))

    expect(status).to be_success
    expect(output.split("\n")).to eq moved.values
    moved.each_key do |name|
      expect(errors).to include("words: requiring \"#{name}\" loads")
      expect(errors).to include("words/#{name}")
    end
  end

  # A program may require the same file twice, as a loader of its own might, and the once in "told
  # once" is what keeps a warning out of a loop that runs a thousand times.
  it "says where a file went once, however often the old path is required" do
    script = ["require \"synset\"", "require \"synset\"",
              "$LOADED_FEATURES.delete_if { |feature| feature.include?(\"words/synset\") }",
              "require \"synset\""]
    _, errors, status = run_program(script)

    expect(status).to be_success
    expect(errors.scan("requiring \"synset\"").length).to eq 1
  end

  # A bare name at the top of lib is one another gem may answer to as well, so it is kept only where
  # a published version of this library had a file by that name: four in 0.4.6, of which evocations
  # is no longer a class here and so is not forwardable. A shim for a name no version ever shipped
  # takes a path away from that other gem and gives nothing back.
  it "keeps a bare path only where a published version shipped one" do
    released = %w[homographs relation synset]
    bare = Dir[File.join(lib, "*.rb")].map { |path| File.basename(path, ".rb") } - %w[words]

    expect(bare.sort).to eq released.sort
  end

  it "keeps the code of each file under lib/words/, and a shim no longer than the line it says" do
    moved.each_key do |name|
      shim = File.join(lib, "#{name}.rb")

      expect(File).to exist(shim)
      expect(File.readlines(shim).length).to be <= 12
      expect(File.readlines(shim).join).to include("require_relative \"words/#{name}\"")
    end
    expect(Words::Synset.instance_method(:words).source_location.first).to end_with "lib/words/synset.rb"
    expect(Words::Homographs.instance_method(:synsets).source_location.first).to end_with "lib/words/homographs.rb"
  end
end
