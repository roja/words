# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "edition"` of some other gem's file
# may have reached it. It loads from words/edition now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/edition"

Words::Deprecation.warn_once("requiring \"edition\" loads Words::Edition, which now lives at " \
                             "words/edition; require \"words\" instead")
