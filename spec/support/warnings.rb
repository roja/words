# frozen_string_literal: true

require "stringio"

# Collects what a block warns about, so that an example can say a warning was given, and given
# once, without the suite's own output carrying it.
module Warnings
  def capture_warnings
    original = $stderr
    $stderr = StringIO.new
    yield
    $stderr.string.lines
  ensure
    $stderr = original
  end
end

RSpec.configure { |config| config.include Warnings }
