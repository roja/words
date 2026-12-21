# frozen_string_literal: true

require "rbconfig"
require "rspec/core/rake_task"

# The suite runs one tier at a time, chosen by tag: the fast tier needs no dictionary and is what an
# edit goes through, `slow` reads a real dictionary, and `nightly` reads a whole one. A spec that
# takes more than five seconds is made fast or tagged `slow`, so the fast tier keeps its wall. The
# commands and the tag rule are in the README's "Working on it".
tiers = {
  "spec" => ["Run the fast tier: no dictionary, and the loop an edit goes through", ["~slow", "~nightly"]],
  "spec:slow" => ["Run the tier that reads a real dictionary", ["slow"]],
  "spec:nightly" => ["Run the tier that reads a whole dictionary", ["nightly"]],
  "spec:all" => ["Run every tier", []]
}

tiers.each do |name, (description, tags)|
  desc description
  RSpec::Core::RakeTask.new(name) do |task|
    task.rspec_opts = tags.map { |tag| "--tag #{tag}" }.join(" ")
    # The task echoes the command it runs, which is half of what a passing run prints and none of
    # what the run is asked: the output budget in the README is measured on what is left.
    task.verbose = false
  end
end

# Asks the documentation tool how much of the public API carries a comment, and refuses a build
# where one does not: a public class or method with no comment is a call a user has to read the
# source to understand. The tool is run through Ruby rather than through its own executable, which
# a bundler set up for the linter does not carry.
desc "Check that every public class and method is documented, and that its tags are known"
task :docs do
  command = [RbConfig.ruby, "-ryard", "-e", "YARD::CLI::CommandParser.run(*ARGV)", "--",
             "stats", "--list-undoc", "--fail-on-warning"]
  output = IO.popen(command, err: %i[child out], &:read)
  # A tag the tool does not know is a comment that says nothing to a reader of the documentation,
  # and it is reported before the count rather than after it.
  abort("the documentation has a fault:\n#{output}") if output.include?("[warn]")
  abort("the public API is not all documented:\n#{output}") if output.include?("Undocumented Objects")

  puts output.lines.grep(/% documented/).first
end

# The recording the mutation check selects its tests from: which test executed which line. Mutant
# answers that question by name instead, picking the example file that names a subject, and most of
# the suite then never runs against a mutation. The recording is written by a run of the fast tier, so it is a
# task of its own and never part of the gate or CI.
namespace :mutation do
  desc "Record which test executed which line, for the mutation check"
  task :record do
    env = { "WORDS_COVERAGE" => "coverage/record" }
    command = [RbConfig.ruby, "-S", "rspec", "--tag", "~slow", "--tag", "~nightly"]
    abort("the recording could not be written") unless system(env, *command)
  end
end

task default: :spec
