# frozen_string_literal: true

module Words
  module Data

    # Princeton's evocation release, read: human judgements about how close one sense is to another.
    #
    # The release is two files of the same length, one line a pair. `controlled.synsets` names the
    # source sense and the destination sense, by sense key; `controlled.standard` holds that pair's
    # scores, one for each rater, normalised. A sense's evocations are the pairs it is the source of,
    # in the release's own order, each with the mean and the median of the scores recorded for it,
    # which are the two lists the 2010 class answered.
    #
    # A sense key names one sense in every edition of WordNet, which is why the release's pairs are
    # read against either edition without a table of ids that would be right for one of them only.
    class Evocation

      # The file that names each pair's two senses, by sense key.
      PAIRS = "controlled.synsets"
      # The file that holds each pair's scores, one for each rater, on the same line as its pair.
      SCORES = "controlled.standard"
      # The decimal places the release records a score to. A mean and a median are rounded to the
      # same places, so that what is answered is the figure the release gives rather than the noise
      # of a float's arithmetic.
      PLACES = 4

      class << self

        # The release this reads, named the way an install names it, so that what is installed and
        # what is read are the same release's digest.
        #
        # @return [Release]
        def release
          Data.release("evocation")
        end

        # Where the installed release is read from, or nil when it is not installed. The directory a
        # release would be kept in is answered whether or not anything is in it, so what says a
        # release is installed is the copy: its files, and a notice recording the archive they came
        # from.
        #
        # @return [String, nil]
        def directory
          path = Data.directory(release)
          path && Archive.installed?(path, release) ? path : nil
        rescue BadWordnetDataset
          nil
        end

        # Whether the release is installed, and so whether a sense can answer its evocations.
        #
        # @return [true, false]
        def installed?
          !directory.nil?
        end

        # The release at one directory, read once for the life of the process: a sense asking for
        # its evocations on every call must not read two files of eight megabytes each time. The key
        # is the whole path, and an install writes a new copy rather than over the one being read,
        # so a re-install is a new directory and a new read.
        #
        # @param [String] directory The installed copy.
        # @return [Evocation]
        def for_directory(directory)
          @for_directory ||= {}
          @for_directory[directory] ||= new(directory)
        end

      end

      # @param [String] directory The installed copy.
      def initialize(directory)
        @directory = directory
      end

      # The pairs any of these sense keys is the source of, in the release's order.
      #
      # @param [Array<String>] keys The sense's own keys, one for each lemma of it.
      # @return [Array<Array(String, Float, Float)>]
      def entries_for(keys)
        keys.flat_map { |key| entries(key) }
      end

      # The pairs one sense key is the source of, in the release's order.
      #
      # @param [String] key The source sense key.
      # @return [Array<Array(String, Float, Float)>] The destination's key, the mean and the median.
      def entries(key)
        table.fetch(key, []).dup
      end

      # How many pairs the release records.
      #
      # @return [Integer]
      def pairs
        table.each_value.sum(&:length)
      end

      # The source sense keys the release holds.
      #
      # @return [Array<String>]
      def sources
        table.keys
      end

      private

      # The release, read once for the life of this object: the two files are read together, so a
      # pair and its scores cannot be taken from different lines.
      def table
        @table ||= read
      end

      def read
        pairs = lines(PAIRS)
        scores = lines(SCORES)
        unless pairs.length == scores.length
          raise BadWordnetDataset, "#{@directory}: #{PAIRS} holds #{pairs.length} lines and " \
                                   "#{SCORES} #{scores.length}, and the two are one line a pair. " \
                                   "Nothing was answered from them."
        end

        table = Hash.new { |hash, key| hash[key] = [] }
        pairs.each_with_index { |line, index| record(table, line, scores[index], index) }
        table
      end

      # One pair's line and its scores, filed under the source sense it belongs to.
      def record(table, line, scores, index)
        source, destination = pair(line, index)
        values = values(scores, index)
        table[source] << [destination, mean(values).round(PLACES), median(values).round(PLACES)]
      end

      def lines(name)
        File.readlines(File.join(@directory, name), chomp: true)
      end

      # A pair's two sense keys, or a refusal naming the line: a line the format cannot hold is not
      # half a record to answer from.
      def pair(line, index)
        found = line.split(" ")
        return found if found.length == 2

        raise BadWordnetDataset, line_message(PAIRS, index, line, "two sense keys, and it holds #{found.length}")
      end

      # One pair's scores, or a refusal naming the line.
      def values(line, index)
        numbers = line.split(" ").map { |field| Float(field, exception: false) }
        return numbers unless numbers.empty? || numbers.any?(&:nil?)

        raise BadWordnetDataset, line_message(SCORES, index, line, "the raters' scores, and it holds " \
                                                                   "something that is not a number")
      end

      def mean(values)
        values.sum / values.length
      end

      def median(values)
        sorted = values.sort
        middle = sorted.length / 2
        return sorted[middle] if sorted.length.odd?

        (sorted[middle - 1] + sorted[middle]) / 2.0
      end

      def line_message(name, index, line, wanted)
        "#{File.join(@directory, name)} line #{index + 1} cannot be read: it holds #{line.inspect}, " \
          "and every line here is #{wanted}."
      end

    end

  end
end
