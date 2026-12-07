# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "dictionary_index"` of some other gem's file
# may have reached it. It loads from words/dictionary_index now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/dictionary_index"

Words::Deprecation.warn_once("requiring \"dictionary_index\" loads Words::DictionaryIndex, which now lives at " \
                             "words/dictionary_index; require \"words\" instead")
