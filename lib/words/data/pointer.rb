# frozen_string_literal: true

require "fileutils"

module Words
  module Data

    # The file naming the copy of a dictionary a reader is given, inside the directory its release is
    # kept in. A re-install writes the copy beside the one that is there and moves this name in one
    # rename, so a reader has the name it read before or the name written after, and both are whole
    # copies: the dictionary is never briefly absent.
    #
    # The file is small enough to read on every resolution, which is what a search for a dictionary
    # does, and it is the only thing a re-install moves.
    module Pointer

      # The name of the file, inside a release's directory, that names the copy read from it.
      FILE = "current"

      class << self

        # The copy of a dictionary in a release's directory that is read: the one the pointer names
        # when it names a copy that is there, and that directory itself when no pointer is there, as
        # for a dictionary a user put there by hand or one an earlier version unpacked.
        #
        # @param [String] edition The directory a release is kept in.
        # @return [String] The directory of the copy read.
        def live(edition)
          copy_name = name(edition)
          return edition if copy_name.nil?

          copy = File.join(edition, copy_name)
          File.directory?(copy) ? copy : edition
        end

        # The name the pointer gives, or nil when there is no pointer or it names something that is
        # not a name inside the directory that holds it. A pointer that went wrong leaves a
        # dictionary unread rather than reading one from somewhere else.
        #
        # @param [String] edition The directory a release is kept in.
        # @return [String, nil] The name of the copy, or nil.
        def name(edition)
          path = File.join(edition, FILE)
          return nil unless File.file?(path)

          pointed_at = File.read(path).strip
          return nil if pointed_at.empty? || pointed_at != File.basename(pointed_at)

          pointed_at
        rescue SystemCallError, IOError
          nil
        end

        # Names a copy in the place of the one before it, in one rename of a file that is already
        # written. Two installs cannot interleave here: the install of a release holds its lock.
        #
        # @param [String] edition The directory a release is kept in.
        # @param [String] copy The copy to name.
        # @return [String] The name written.
        def point_at(edition, copy)
          pointer = File.join(edition, FILE)
          written = "#{pointer}.written"
          FileUtils.mkdir_p(edition)
          File.write(written, "#{File.basename(copy)}\n")
          File.rename(written, pointer)
          File.basename(copy)
        end

      end

    end

  end
end
