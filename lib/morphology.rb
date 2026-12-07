# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "morphology"` of some other gem's file
# may have reached it. It loads from words/morphology now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/morphology"

Words::Deprecation.warn_once("requiring \"morphology\" loads Words::Morphology, which now lives at " \
                             "words/morphology; require \"words\" instead")
