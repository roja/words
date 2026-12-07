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

      # Windows refuses to replace a file another handle has open, and refuses to read one that is
      # being replaced, for as long as that handle is open. A reader holds this file open only for
      # the length of the read that names a copy, so the two calls that touch it while an install
      # runs are tried again for a moment before a refusal is answered.
      #
      # How many times such a call is tried again.
      ATTEMPTS = 50
      # How long to wait between those tries, in seconds: far longer than a read, and far shorter
      # than a program's patience.
      PAUSE = 0.002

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

          pointed_at = attempt { File.read(path) }.strip
          return nil if pointed_at.empty? || pointed_at != File.basename(pointed_at)

          pointed_at
        rescue SystemCallError, IOError
          nil
        end

        # Names a copy in the place of the one before it, in one rename of a file that is already
        # written. The file is made exclusively, so a name already there, a link planted at it
        # among others, is refused rather than written through: the directory a release is kept in
        # can be one another account writes in. Two installs cannot interleave here: the install of
        # a release holds its lock.
        #
        # @param [String] edition The directory a release is kept in.
        # @param [String] copy The copy to name.
        # @return [String] The name written.
        def point_at(edition, copy)
          pointer = File.join(edition, FILE)
          written = "#{pointer}.written"
          FileUtils.mkdir_p(edition)
          return File.basename(copy) unless written_exclusively(written, "#{File.basename(copy)}\n")

          attempt { File.rename(written, pointer) }
          File.basename(copy)
        end

        private

        # Writes a file of the name given, and answers whether it did. The name is not followed and
        # not reused: a file already there refuses the write, which leaves the pointer as it was
        # rather than naming a copy through somebody else's link.
        def written_exclusively(path, text)
          File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::BINARY, 0o600) do |file|
            file.write(text)
          end
          true
        rescue SystemCallError
          false
        end

        # Runs a call Windows refuses while another handle holds the file, trying it again for a
        # moment. On a system that refuses a call for its own reasons a refusal is the answer, and
        # is raised at once rather than waited on.
        #
        # @yieldreturn [Object] What the call answers.
        # @return [Object] What the call answered.
        def attempt
          refusals = 0
          begin
            yield
          rescue SystemCallError
            raise unless Words::Data.windows? && refusals < ATTEMPTS

            refusals += 1
            sleep PAUSE
            retry
          end
        end

      end

    end

  end
end
