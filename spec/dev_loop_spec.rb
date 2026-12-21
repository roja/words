# frozen_string_literal: true

require "open3"
require "shellwords"
require "tmpdir"

# What a run of the suite prints is read by whoever made the change, and often by a program rather
# than a person: a passing run of the fast tier is read for every change, and every example it names
# is bytes spent on an answer nobody asked for. So a passing run prints its summary and one character
# per example it ran, an example that is pending says why, and a failing run still says which example
# failed, what it expected and where it stands. What is held here is that shape, against this
# project's own options; the tier's byte count follows from how many examples it holds.
RSpec.describe "what a run of the suite prints" do
  # This project's own output options, without the helper they require: a suite in a directory of
  # its own has no `.rspec` to read, and what a run here prints is what these options say it prints.
  def project_options
    path = File.expand_path("../.rspec", __dir__)

    File.readlines(path, chomp: true)
        .reject { |line| line.start_with?("--require") }
        .flat_map { |line| Shellwords.split(line) }
  end

  # A suite in a directory of its own, so this project's helper does not apply: the shape of the
  # output is what is measured, not a spec of the library.
  def run_suite(body)
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "sample_spec.rb"), body)
      command = [RbConfig.ruby, Gem.bin_path("rspec-core", "rspec"), *project_options,
                 "--no-color", "sample_spec.rb"]

      # Standard output alone: a Ruby that warns as it loads writes that to the error stream, and a
      # warning about the Ruby is not a thing the run of the suite says.
      output, _errors, status = Open3.capture3(*command, chdir: dir)
      [output, status]
    end
  end

  it "prints a passing run as its summary and one character per example, naming none of them" do
    output, status = run_suite(<<~SPEC)
      RSpec.describe "a word" do
        it "is read back with the senses it has" do
          expect(2 + 2).to eq 4
        end

        it "keeps the order its senses were written in" do
          expect([3, 1]).to eq [3, 1]
        end
      end
    SPEC

    expect(status).to be_success
    expect(output).to include("2 examples, 0 failures")
    # The two dots and the summary are the whole of what this run may cost, so a formatter that
    # starts naming examples or printing a table per run is over the line before the tier grows.
    expect(output.bytesize).to be < 1024
    expect(output).not_to include("is read back with the senses it has")
    expect(output).not_to include("keeps the order its senses were written in")
  end

  it "prints a failing run with the example, what it expected, and where it failed" do
    output, status = run_suite(<<~SPEC)
      RSpec.describe "a word" do
        it "answers a sense for a word it does not hold" do
          expect(1).to eq 2
        end
      end
    SPEC

    expect(status).not_to be_success
    expect(output).to include("answers a sense for a word it does not hold")
    expect(output).to include("expected: 2")
    expect(output).to match(/sample_spec\.rb:\d+/)
  end
end
