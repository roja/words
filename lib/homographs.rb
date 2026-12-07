# frozen_string_literal: true

# The library used to sit at the top of lib/, where a `require "homographs"` of some other gem's file
# may have reached it. It loads from words/homographs now, and a program that required the old path is
# told once where it went.
require_relative "words/deprecation"
require_relative "words/homographs"

Words::Deprecation.warn_once("requiring \"homographs\" loads Words::Homographs, which now lives at " \
                             "words/homographs; require \"words\" instead")
