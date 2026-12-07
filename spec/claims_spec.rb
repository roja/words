# frozen_string_literal: true

require "yaml"

# What the README says about where the gem runs is worth what CI proves, so a Ruby version or a
# system named there and not run there fails here rather than on a user's machine.
RSpec.describe "what the gem says about where it runs" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:workflow) { YAML.load_file(File.join(root, ".github/workflows/ci.yml")) }
  let(:jobs) { workflow.fetch("jobs") }
  let(:readme) { File.read(File.join(root, "README.md")) }
  let(:gemspec) { Gem::Specification.load(File.join(root, "words.gemspec")) }

  # The runner each named system is tested on: GitHub's images, one per system.
  def systems_named
    { "Linux" => "ubuntu-latest", "macOS" => "macos-latest", "Windows" => "windows-latest" }
  end

  # Every runner the workflow uses, over every job.
  def systems
    jobs.map { |_, job| job.dig("strategy", "matrix", "os") || job["runs-on"] }.flatten.uniq
  end

  # Every Ruby version the workflow runs, whether from a matrix or from one job's setup step.
  def rubies
    declared = jobs.map do |_, job|
      job.dig("strategy", "matrix", "ruby") || job["steps"].filter_map { |step| step.dig("with", "ruby-version") }
    end
    declared.flatten.map(&:to_s).uniq
  end

  it "runs the oldest Ruby the gem says it needs" do
    floor = gemspec.required_ruby_version.to_s[/\d+\.\d+/]

    expect(rubies).to include(floor)
  end

  it "runs every system the README says the gem works on" do
    named = readme.scan(/\b(#{systems_named.keys.join('|')})\b/).flatten.uniq
    expect(named).not_to be_empty, "the README names no system"

    runners = systems
    named.each do |system|
      expect(runners).to include(systems_named.fetch(system)), "the README names #{system}, which no CI job runs on"
    end
  end

  # The quickest claim to break: a system the tests run on but the built gem was never installed on.
  it "installs the built gem and runs the quick start on each of those systems" do
    quickstart = jobs.dig("quickstart", "strategy", "matrix", "os")
    expect(quickstart).to match_array(systems_named.values)
  end

  # The README points at examples.rb as the place to see more, so something has to run it: a file a
  # document points at and nothing runs is a claim nobody checks.
  it "runs the examples file the README points at" do
    expect(readme).to include("[examples.rb](examples.rb)")
    expect(File).to exist(File.join(root, "examples.rb"))

    steps = jobs.values.flat_map { |job| job["steps"] }.filter_map { |step| step["run"] }
    expect(steps.join("\n")).to include("ruby examples.rb")
  end

  # A tag the README filters on, or a tier it names, has to be a tier the suite knows: a filter for
  # a tag no example carries reads as if it did something.
  it "names only the tiers the suite declares" do
    named = readme.scan(/--tag ~?(\w+)/).flatten.uniq
    declared = Dir[File.join(root, "spec/**/*.rb")].flat_map { |file| File.read(file).scan(/:(\w+)\b/) }.flatten.uniq

    expect(named - declared).to be_empty, "the README filters on #{named - declared}, which the suite does not declare"
  end
end
