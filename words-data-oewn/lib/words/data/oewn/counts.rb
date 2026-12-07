# frozen_string_literal: true

module Words
  module Data
    module Oewn

      # Carries Princeton WordNet 3.0's sense tag counts across to Open English WordNet's senses.
      #
      # Open English WordNet ships no `cntlist`, so the count of how often a sense was tagged in the
      # semantic concordance has no source in that edition. The edition began as Princeton 3.0 and
      # kept most of its sense keys, so the count travels by key: a sense here is given the count
      # Princeton holds for the sense of the same key.
      #
      # A key is compared in one spelling. Open English WordNet's export writes `-apos-`, `-sol-`
      # and `-plus-` where a character cannot appear in a key, and writes a hyphen inside a lemma as
      # two, so the same sense is spelled two ways in the two editions.
      module Counts

        # The escapes an Open English WordNet key writes in place of a character it cannot hold.
        ESCAPES = { "-apos-" => "'", "-sol-" => "/", "-plus-" => "+" }.freeze

        class << self

          # A sense key in one spelling, so that two editions' keys can be compared.
          #
          # @param [String] key A sense key.
          # @return [String] The key with its escapes read back and its runs of hyphens taken as one.
          def normalise(key)
            text = key.to_s
            ESCAPES.each { |escape, character| text = text.gsub(escape, character) }
            text.gsub(/-+/, "-")
          end

          # Princeton's tag-sense counts, by the normalised spelling of the key they belong to.
          #
          # @param [String] path The path of Princeton's `cntlist`.
          # @return [Hash{String => Array(Integer, Integer)}] The count and the sense count, by key.
          # @raise [ArgumentError] If two Princeton keys share a spelling, so one could take the
          #   other's count.
          def princeton_counts(path)
            counts = {}
            File.foreach(path) { |line| add(counts, line) }
            counts
          end

          # Writes a `cntlist` for the edition whose sense index was given: one line per sense that
          # Princeton holds a count for, in the shape Princeton's own file uses, with the key written
          # as this edition writes it. A sense Princeton names no key for is left out, so that a
          # count this edition does not have is absent rather than zero.
          #
          # @param [String] princeton The path of Princeton WordNet 3.0's `cntlist`.
          # @param [String] oewn The path of this edition's `index.sense`.
          # @param [String] out Where to write the file.
          # @return [Hash] Senses read, senses carrying a count, senses left without one.
          def carry(princeton:, oewn:, out:)
            counts = princeton_counts(princeton)
            lines, senses = lines_for(oewn, counts)
            File.write(out, lines.join)
            { senses: senses, carried: lines.size, without: senses - lines.size }
          end

          private

          def add(counts, line)
            count, key, sense_count = line.split
            return if sense_count.nil?

            spelling = normalise(key)
            raise ArgumentError, "two Princeton keys read as #{spelling.inspect}" if counts.key?(spelling)

            counts[spelling] = [count.to_i, sense_count.to_i]
          end

          def lines_for(path, counts)
            senses = 0
            lines = File.foreach(path).filter_map do |line|
              key = line.split.first
              next if key.nil?

              senses += 1
              line_for(key, counts)
            end
            [lines, senses]
          end

          def line_for(key, counts)
            found = counts[normalise(key)]
            "#{found[0]} #{key} #{found[1]}\n" unless found.nil?
          end

        end

      end

    end
  end
end
