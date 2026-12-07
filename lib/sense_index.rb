# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "sense_index"` of some other gem's file
# may have reached it. It loads from words/sense_index now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/sense_index"

Words::Deprecation.warn_once("requiring \"sense_index\" loads Words::SenseIndex, which now lives at " \
                             "words/sense_index; require \"words\" instead")
