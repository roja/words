# frozen_string_literal: true

module Words

  # The complaints a call that used to work makes, once each: a program written against an earlier
  # version of the gem goes on running, and is told in one line what has taken the place of what it
  # called. A warning is made once per message for the life of the process, so a program that makes
  # the call in a loop is told once rather than once per call.
  module Deprecation

    # The messages already made.
    @made = {}
    @lock = Mutex.new

    class << self

      # Warns, once per message, that a call is no longer what it was, and what to do instead.
      #
      # @param [String] message What has gone, and what to use in its place.
      # @return [nil] Nothing.
      def warn_once(message)
        @lock.synchronize do
          return nil if @made[message]

          @made[message] = true
        end
        warn("words: #{message}")
        nil
      end

      # Forgets the messages already made, so that a suite can watch one being given from the start.
      #
      # @return [nil] Nothing.
      def forget
        @lock.synchronize { @made.clear }
        nil
      end

    end

  end

end
