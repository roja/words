# frozen_string_literal: true

require "json"
require "open3"

# A dictionary small enough to write in an example, and the recorder's own readers run over it.
#
# `spec/support/record_lexicon.py` records what an outside reader answers for a whole dictionary, and
# the nightly tier reads a disagreeing block as the gem's fault, so a fault in the recorder is
# reported against the product, which is what three drifts in one block's reading did before a trace
# found them. Its readers import NLTK only inside `main`, so they run here over a fixture of six
# senses' worth of files, with `spec/support/read_recorder.py` standing in for the reader.
module RecorderFixture

  module_function

  PYTHON = ENV.fetch("WORDS_PYTHON", "python3")

  SUPPORT = __dir__

  READER = File.join(__dir__, "read_recorder.py")

  # The files of the fixture, as the recorder reads them: one data file of the senses, the index
  # files that list them, `index.sense` for their counts, and a `cntlist.rev` that spells a
  # satellite adjective's key with the data file's own marker.
  #
  # `resting` is a sense the index writes as a count of zero and a `cntlist` beside it counts, which
  # is the shape of the copy the data gem ships: every sense of that copy's index is a zero, and the
  # counts are the list's. `3-hitter`'s key writes its hyphen as two, as Open English WordNet 2025's
  # export does, so the index's spelling of a lemma and the data file's are not the same word.
  FILES = {
    "data.noun" => ["00001740 03 n 01 dog 0 000 | A domesticated canine .",
                    "00091013 04 n 01 canvass 0 000 | A poll of opinions .",
                    "00091015 05 n 01 3-hitter 0 000 | A batter who has hit three times ."],
    "data.verb" => ["00045678 30 v 01 abandon 0 000 | To give up completely ."],
    "data.adj" => ["00001234 00 s 01 above 0 000 | Appearing earlier in a text .",
                   "00009183 00 s 01 abandoned 0 000 | Left behind .",
                   "00009184 00 s 01 idle 0 000 | Not in use .",
                   "00009500 00 s 01 resting 0 000 | Not moving ."],
    "index.noun" => ["canvass n 1 0 00091013", "canvass n 1 0 00091013", "dog n 1 0 00001740",
                     "3-hitter n 1 0 00091015"],
    "index.verb" => ["abandon v 1 0 00045678"],
    "index.adj" => ["above a 1 0 00001234", "abandoned a 1 0 00009183", "idle a 1 0 00009184",
                    "resting a 1 0 00009500"],
    "verb.exc" => ["abandoned abandon"],
    "index.sense" => ["dog%1:05:00:: 00001740 1 5",
                      "canvass%1:04:00:: 00091013 1 2",
                      "abandon%2:40:00:: 00045678 1 30",
                      "abandoned%3:00:00:: 00009183 1 1",
                      "above%5:00:00:preceding:00 00001234 1 13",
                      "idle%3:00:00:: 00009184 1 0",
                      "resting%5:00:00:: 00009500 1 0",
                      "3--hitter%1:04:00:: 00091015 1 3"],
    "cntlist" => ["7 resting%5:00:00:: 1"],
    "cntlist.rev" => ["5 dog%1:05:00::",
                      "2 canvass%1:04:00::",
                      "30 abandon%2:40:00::",
                      "1 abandoned%3:00:00::",
                      "13 above%5:00:00:preceding(a):00"]
  }.freeze

  # Write the fixture's files into a directory and answer it.
  #
  # @param [String] directory The directory to write them to.
  # @return [String] The directory.
  def write(directory)
    FILES.each do |name, lines|
      File.write(File.join(directory, name), lines.map { |line| "#{line}\n" }.join)
    end
    directory
  end

  # The readers' answers over the fixture, as the driver prints them.
  #
  # @param [String] directory The directory the fixture was written to.
  # @return [Hash] One entry for each shape the examples ask about.
  def answers(directory)
    output, error, status = Open3.capture3(PYTHON, "-S", "-I", "-B", READER, directory, SUPPORT)
    raise "the recorder's readers answered nothing: #{error}" unless status.success?

    JSON.parse(output)
  rescue Errno::ENOENT
    raise "#{PYTHON} is not on this machine, and the recorder's readers are run by it: this example " \
          "fails rather than skips, because a skip is a run that says nothing about the recorder"
  end

end
