# frozen_string_literal: true

require "optparse"

module Words

  # The command `bin/build_wordnet` was, since 2010: it read a WordNet directory and built a dataset
  # from it, which a lookup then read. This version reads the dictionary's own files, so there is
  # nothing to build, and a script or an install note that still calls the command would fail on a
  # file that is no longer there.
  #
  # It is kept as the smallest thing that does what it was called for: it fetches a dictionary, as
  # `words data install` does, and says in one line what it did. The arguments that still mean
  # something keep their meaning, and the ones that named a dataset that is gone are accepted and
  # answered rather than refused, so a call written years ago goes on working.
  module BuildWordnet

    # What the command prints when it is asked how to be used, or given something it cannot parse.
    USAGE = <<~USAGE
      usage: build_wordnet [--wordnet PATH] [--quiet]
             build_wordnet --help

      Fetches a dictionary, as `words data install` does, and prints one line saying what it did.
      A built dataset is no longer made: a lookup reads the dictionary's own data files.

        -w, --wordnet PATH   a dictionary directory to read, or an archive of one to install
        -q, --quiet          print the one line and nothing else
        -t, --build-tokyo    accepted; the Tokyo Cabinet dataset is no longer built
        -x, --build-tokyo-with-evocations   accepted; nothing of it is built
        -e, --build-pure-evocations         accepted; nothing of it is built
        -h, --help           print this
    USAGE

    # The dictionary the command fetches when it is not pointed at one.
    EDITION = "princeton-3.0"

    # What a flag that named the Tokyo dataset now says: nothing of it is built, and nothing in a
    # program depends on it.
    NOTHING_TO_BUILD = "the Tokyo Cabinet dataset is no longer built, and nothing in a program depends " \
                       "on it"

    # What a flag that named the evocations now says: they are read from Princeton's release, which is
    # fetched rather than built, so a script that asked for a dataset to be built is told what to run.
    EVOCATIONS_FETCHED = "evocations are read from Princeton's evocation release rather than built, and " \
                         "`words data install evocation` fetches it"

    class << self

      # Runs the command.
      #
      # @param [Array<String>] arguments The arguments as given.
      # @param [IO] out Where the answer is written.
      # @param [IO] err Where a complaint is written.
      # @return [Integer] The exit status.
      def run(arguments, out: $stdout, err: $stderr)
        options = parsed(arguments, err: err)
        return 2 if options.nil?
        return help(out) if options[:help]

        act(options, out: out)
      rescue BadWordnetDataset => e
        err.puts("words: #{e.message}")
        1
      end

      private

      # The options the arguments name, or nil when they cannot be parsed, having said why and shown
      # the shapes the command takes.
      def parsed(arguments, err:)
        options = { quiet: false, built: [], help: false, paths: [] }
        parser(options).parse(arguments)
        options
      rescue OptionParser::ParseError => e
        err.puts("words: #{e.message}")
        err.puts(USAGE)
        nil
      end

      # What the call asks for: the dictionary it names, or a fetch of the one this command fetched
      # when it built datasets.
      def act(options, out:)
        say_what_a_dataset_flag_means(options[:built], out) unless options[:quiet]

        path = options[:paths].first
        return install(EDITION, out: out) if path.nil?

        read(path, out: out)
      end

      # What each dataset flag a script may still pass now means, in the order the two went: the
      # Tokyo dataset is gone, and the evocations are fetched from the release Princeton still
      # serves rather than built here.
      def say_what_a_dataset_flag_means(built, out)
        out.puts("words: #{NOTHING_TO_BUILD}") if built.include?(:tokyo)
        out.puts("words: #{EVOCATIONS_FETCHED}") if built.include?(:evocations)
      end

      # The options the 2010 command took. The path is gathered rather than answered here, and the
      # dataset flags are gathered so that saying them is not a refusal.
      def parser(options)
        OptionParser.new do |given|
          given.on("-w", "--wordnet PATH") { |value| options[:paths] << value }
          given.on("-q", "--quiet") { options[:quiet] = true }
          given.on("-t", "--build-tokyo") { naming(options, :tokyo) }
          given.on("-x", "--build-tokyo-with-evocations") { naming(options, :tokyo, :evocations) }
          given.on("-e", "--build-pure-evocations") { naming(options, :evocations) }
          given.on("-h", "--help") { options[:help] = true }
        end
      end

      # Records that a flag named a dataset, so that each flag is answered with what became of the
      # dataset it named rather than both being answered with one sentence.
      def naming(options, *datasets)

        datasets.each { |dataset| options[:built] << dataset }

      end

      def help(out)
        out.puts(USAGE)
        0
      end

      # The path the command was pointed at. A directory is read where it lies, which is what the
      # command used to build a dataset for; a file is an archive of a dictionary, which is verified
      # and unpacked rather than trusted.
      def read(path, out:)
        return install(EDITION, archive: path, out: out) if File.file?(path)
        raise BadWordnetDataset, "there is no dictionary at #{path}" unless File.directory?(path)

        out.puts("words: read #{Edition.name_of(Edition.of(path))} in #{path}; nothing to build, " \
                 "a lookup reads the dictionary's own files")
        0
      end

      # Fetches a dictionary, or unpacks one from an archive already downloaded, and says what it did.
      def install(name, out:, archive: nil)
        directory = Data.install(name, archive)
        from = archive ? " from #{archive}" : ""

        out.puts("words: installed #{Data.release(name).name}#{from} in #{directory}")
        0
      end
    end
  end
end
