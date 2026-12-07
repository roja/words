# frozen_string_literal: true

source "https://rubygems.org/"

gemspec

# The linter needs a newer Ruby than the oldest version the gem supports, so it lives in
# its own group: the suite runs everywhere with `BUNDLE_WITHOUT=lint`, and the lint job
# installs it.
group :lint do
  gem "rubocop", "~> 1.0", require: false
  gem "rubocop-packaging", "~> 0.5", require: false
  gem "rubocop-performance", "~> 1.20", require: false
  gem "rubocop-rspec", "~> 3.0", require: false
  gem "yard", "~> 0.9", require: false
end

# The mutation check runs the whole fast tier once per mutation, which is minutes an hour and no part
# of what a user runs: it lives in its own group, and CI leaves it out beside the linter.
group :mutation do
  gem "mutant", "~> 0.17", require: false
  gem "mutant-rspec", "~> 0.17", require: false
  gem "simplecov", "~> 1.2", require: false
end
