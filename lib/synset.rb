# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "synset"` of some other gem's file
# may have reached it. It loads from words/synset now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/synset"

Words::Deprecation.warn_once("requiring \"synset\" loads Words::Synset, which now lives at " \
                             "words/synset; require \"words\" instead")
