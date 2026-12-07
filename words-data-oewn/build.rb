#!/usr/bin/env ruby
# frozen_string_literal: true

# Builds the data gem. Run this before `gem build words-data-oewn.gemspec`, from this directory.
#
# Usage: ruby words-data-oewn/build [--oewn PATH] [--princeton PATH] [--out DIR]
#
#   --oewn       an archive already downloaded, which is verified rather than fetched
#   --princeton  a directory of Princeton WordNet 3.0 files, read for the tag-sense counts and for
#                its licence text; fetched into a temporary directory when it is not named
#   --out        where the edition is unpacked (default words-data-oewn/data)
#
# What it does: takes Open English WordNet 2025's release, refuses it unless its digest is the one
# this file records, unpacks it, writes the tag-sense counts Princeton WordNet 3.0 holds under the
# keys this edition spells, and writes the notices both licences need.

require "fileutils"
require "tmpdir"

require_relative "lib/words/data/oewn/archive"
require_relative "lib/words/data/oewn/counts"

# The build of the data gem: where the edition and the counts come from, and what the build records.
module Build

  OEWN_URL = "https://github.com/globalwordnet/english-wordnet/releases/download/2025-edition/english-wordnet-2025.zip"
  OEWN_SHA256 = "73355e48f8117a24ca9ebc23ed75b35434e6cd21cc9dd3984e80aff5a5f63636"
  # The distribution, not the data-only archive: it carries the licence text and the cntlist.
  PRINCETON_URL = "https://wordnetcode.princeton.edu/3.0/WordNet-3.0.tar.gz"
  PRINCETON_SHA256 = "640db279c949a88f61f851dd54ebbb22d003f8b90b85267042ef85a3781d3a52"

  module_function

  def main(arguments)
    options = parse(arguments)
    out = File.expand_path(options[:out] || File.join(__dir__, "data"))
    Dir.mktmpdir("words-data-oewn") { |scratch| build(options, out, scratch) }
  end

  def build(options, out, scratch)
    archive = Words::Data::Oewn::Archive.new(url: OEWN_URL, sha256: OEWN_SHA256)
    edition = options[:oewn] || archive.download(File.join(scratch, "oewn.zip"))
    archive.verify(edition)
    archive.unpack(edition, out)
    princeton = options[:princeton] || princeton_in(scratch)
    counts = carry(princeton, out)
    notices(princeton, out, counts)
    report(out, counts)
  end

  def parse(arguments)
    options = {}
    until arguments.empty?
      case (flag = arguments.shift)
      when "--oewn" then options[:oewn] = arguments.shift
      when "--princeton" then options[:princeton] = arguments.shift
      when "--out" then options[:out] = arguments.shift
      else abort "words-data-oewn: no such option #{flag.inspect}"
      end
    end
    options
  end

  # A directory of Princeton WordNet 3.0 files: the distribution unpacked in a temporary directory.
  def princeton_in(scratch)
    archive = Words::Data::Oewn::Archive.new(url: PRINCETON_URL, sha256: PRINCETON_SHA256)
    path = archive.download(File.join(scratch, "princeton.tar.gz"))
    archive.verify(path)
    system("tar", "xzf", path, "-C", scratch, exception: true)
    File.join(scratch, "WordNet-3.0", "dict")
  end

  def carry(princeton, out)
    Words::Data::Oewn::Counts.carry(princeton: File.join(princeton, "cntlist"),
                                    oewn: File.join(out, "index.sense"),
                                    out: File.join(out, "cntlist"))
  end

  # The edition ships no licence file of its own, and Princeton's terms travel with the counts, so
  # both notices are written here and both travel inside the gem. How far the counts reach is
  # written into the notice, because a reader of it holds the gem rather than the program that
  # counts them.
  def notices(princeton, out, counts)
    File.write(File.join(out, "NOTICE.txt"), notice(counts))
    FileUtils.cp(licence_in(princeton), File.join(out, "LICENSE-princeton"))
  end

  # A count a person reads: the figures the notice gives are large, and a separator is what makes
  # one readable.
  def with_commas(number)
    number.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
  end

  def notice(counts)
    <<~NOTICE
      Open English WordNet 2025, unpacked for the words gem.

      Open English WordNet 2025, release 2025-edition, made by the Open English WordNet team and
      published from https://github.com/globalwordnet/english-wordnet, licensed under Creative
      Commons Attribution 4.0 International (CC BY 4.0),
      https://creativecommons.org/licenses/by/4.0/. The edition derives from Princeton WordNet,
      whose words, senses and relations it carries forward under the licence below.

      The edition's files name no individual authors and carry no citation file, so this notice
      credits the team that publishes it; a work that reproduces the data should cite the release
      itself, as its repository asks.

      The sense tag counts in cntlist are carried across from Princeton WordNet 3.0 by sense key:
      #{with_commas(counts[:carried])} of the #{with_commas(counts[:senses])} senses carry one. A sense no count is recorded for
      answers none, never zero, and this edition's own index writes zero for every sense.

      Princeton WordNet 3.0, Copyright 2006 by Princeton University. All rights reserved. Its licence
      is reproduced verbatim in LICENSE-princeton beside this notice.
    NOTICE
  end

  # Princeton's licence: inside an installed dictionary, and one level above the data files in the
  # distribution as it ships.
  def licence_in(princeton)
    found = [File.join(princeton, "LICENSE"), File.join(princeton, "..", "LICENSE")]
            .map { |path| File.expand_path(path) }.find { |path| File.exist?(path) }
    return found if found

    abort "words-data-oewn: there is no LICENSE in #{princeton} or beside it, and Princeton's terms " \
          "have to travel with the counts it contributed."
  end

  def report(out, counts)
    bytes = Dir.glob(File.join(out, "**", "*")).sum { |path| File.file?(path) ? File.size(path) : 0 }
    puts "words-data-oewn: unpacked into #{out} (#{bytes} bytes)"
    puts "words-data-oewn: #{counts[:carried]} of #{counts[:senses]} senses carry a tag-sense count; " \
         "#{counts[:without]} have none, which is absent rather than zero"
  end

end

Build.main(ARGV) if $PROGRAM_NAME == __FILE__
