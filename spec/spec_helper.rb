# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "words"

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  # Tiers are chosen by tag: the fast tier runs by default, `slow` needs a real WordNet
  # dictionary and runs when a dictionary is available, `nightly` runs overnight.
  config.filter_run_when_matching :focus
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed

  # A dictionary directory holding the WordNet data files, if this machine has one.
  config.add_setting :wordnet_dataset
  config.wordnet_dataset = ENV["WORDS_WORDNET"] ||
                           Words::DEFAULT_WORDNET_LOCATIONS.find do |dir|
                             File.exist?(File.join(dir, "data.noun"))
                           end
end
