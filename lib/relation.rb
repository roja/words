# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "relation"` of some other gem's file
# may have reached it. It loads from words/relation now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/relation"

Words::Deprecation.warn_once("requiring \"relation\" loads Words::Relation, which now lives at " \
                             "words/relation; require \"words\" instead")
