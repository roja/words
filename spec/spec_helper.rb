# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

# The mutation check asks which test executed the line it mutated, and mutant's own selection answers
# it by name: the example file that names a subject, which leaves most of the suite unrun and makes a
# survivor list meaningless. A per test recording answers it with what actually ran. Recording costs
# a whole run of the tier, so it happens only when WORDS_COVERAGE names where to write it.
if ENV["WORDS_COVERAGE"]
  require "simplecov"

  SimpleCov.start do
    track_tests
    coverage_dir ENV.fetch("WORDS_COVERAGE")
    add_filter "/spec/"
    # The recording mutant reads is `coverage.json`, which the HTML formatter does not write.
    formatter SimpleCov::Formatter::JSONFormatter
  end
end

require "fileutils"
require "tmpdir"
require "words"

Dir[File.expand_path("support/**/*.rb", __dir__)].sort.each { |helper| require helper }

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  # Tiers are chosen by tag: the fast tier runs by default, `slow` needs a real WordNet dictionary
  # and runs when a dictionary is available, and `nightly` reads a whole dictionary, which takes
  # minutes, so it runs on a schedule rather than on every change.
  config.filter_run_when_matching :focus
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed

  # A warning about a call that has gone is given once in the life of a process, so an example
  # that watches one being given starts from none having been given.
  config.before { Words::Deprecation.forget }

  # A dictionary directory holding the WordNet data files, if this machine has one.
  config.add_setting :wordnet_dataset
  config.wordnet_dataset = ENV["WORDS_WORDNET"] ||
                           Words::DEFAULT_WORDNET_LOCATIONS.find do |dir|
                             File.exist?(File.join(dir, "data.noun"))
                           end

  # A second dictionary in another edition, for the examples that read both.
  config.add_setting :oewn_dataset
  config.oewn_dataset = ENV["WORDS_OEWN"]

  # The Open English WordNet 2026 release, for the examples that read the year this version names
  # 2026 rather than 2025.
  config.add_setting :oewn2026_dataset
  config.oewn2026_dataset = ENV["WORDS_OEWN_2026"]

  # The Open English WordNet 2023 and 2024 releases, which print the same notice as 2025's and are
  # refused as editions this version cannot identify.
  config.add_setting :oewn2023_dataset
  config.oewn2023_dataset = ENV["WORDS_OEWN_2023"]
  config.add_setting :oewn2024_dataset
  config.oewn2024_dataset = ENV["WORDS_OEWN_2024"]

  # The data gem's copy of Open English WordNet 2025, for the examples that read the copy a user
  # installs: the edition's files with every count left at zero in `index.sense` and the counts in a
  # `cntlist` beside it, which the gem fills a zero from.
  config.add_setting :datagem_dataset
  config.datagem_dataset = ENV["WORDS_DATAGEM"]

  # The lookup index is cached under the user's cache directory; keep a suite's copies in a
  # directory of its own, so a test run never writes over what a real use of the gem cached.
  #
  # The directory is made when a suite starts rather than when this file loads, because the
  # mutation check forks a loaded suite once per mutation: a directory made at load belongs to the
  # parent that forked, and the first process to finish takes it from every process still running,
  # which is a suite that failed after its examples had passed.
  spec_cache = nil
  config.before(:suite) do
    if ENV["WORDS_CACHE_DIR"].to_s.empty?
      spec_cache = Dir.mktmpdir("words-spec-cache")
      ENV["WORDS_CACHE_DIR"] = spec_cache
    end
  end
  config.after(:suite) { FileUtils.remove_entry(spec_cache) if spec_cache }
end
