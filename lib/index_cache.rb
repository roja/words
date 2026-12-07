# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "index_cache"` of some other gem's file
# may have reached it. It loads from words/index_cache now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/index_cache"

Words::Deprecation.warn_once("requiring \"index_cache\" loads Words::IndexCache, which now lives at " \
                             "words/index_cache; require \"words\" instead")
