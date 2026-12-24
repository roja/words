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
        -q, --quiet          accepted; the one line is printed either way
        -t, --build-tokyo    accepted; the Tokyo Cabinet dataset is no longer built
        -x, --build-tokyo-with-evocations   accepted; nothing of it is built
        -e, --build-pure-evocations         accepted; evocations are fetched, not built
        -h, --help           print this
    USAGE

    # The dictionary the command fetches when it is not pointed at one.
    EDITION = "princeton-3.0"

    # What each flag that named a dataset now means, and is told in the one line the command prints:
    # the dataset is gone and nothing in a program depends on it, or, for the evocations, the release
    # they are read from is fetched rather than built here.
    FLAGS = {
      "--build-tokyo" => "nothing is built for it",
      "--build-tokyo-with-evocations" => "nothing is built for it",
      "--build-pure-evocations" => "evocations are fetched by `words data install evocation`"
    }.freeze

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
        options = { accepted: [], help: false, paths: [] }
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
        path = options[:paths].first
        return install(EDITION, out: out, accepted: options[:accepted]) if path.nil?

        read(path, out: out, accepted: options[:accepted])
      end

      # What a flag that named a dataset now means, as a clause on the one line the command prints.
      # A flag is named so that a person reading the line sees that it was accepted rather than
      # passed over, and what became of the dataset it asked for.
      def accepted_clause(accepted)
        return "" if accepted.empty?

        "; #{accepted.map { |flag| "#{flag} accepted, #{FLAGS.fetch(flag)}" }.join('; ')}"
      end

      # The options the 2010 command took. The path is gathered rather than answered here, and the
      # dataset flags keep their names so that the line can say which ones were given.
      def parser(options)
        OptionParser.new do |given|
          given.on("-w", "--wordnet PATH") { |value| options[:paths] << value }
          # The 2010 command printed a verbose account of what it built unless this was given.
          # There is one line now and it is the whole answer, so the flag is accepted and asks for
          # nothing.
          given.on("-q", "--quiet")
          given.on("-t", "--build-tokyo") { options[:accepted] << "--build-tokyo" }
          given.on("-x", "--build-tokyo-with-evocations") { options[:accepted] << "--build-tokyo-with-evocations" }
          given.on("-e", "--build-pure-evocations") { options[:accepted] << "--build-pure-evocations" }
          given.on("-h", "--help") { options[:help] = true }
        end
      end

      def help(out)
        out.puts(USAGE)
        0
      end

      # The path the command was pointed at. A directory is read where it lies, which is what the
      # command used to build a dataset for; a file is an archive of a dictionary, which is verified
      # and unpacked rather than trusted.
      def read(path, out:, accepted: [])
        return install(EDITION, archive: path, out: out, accepted: accepted) if File.file?(path)

        raise BadWordnetDataset, "there is no dictionary at #{path}" unless File.directory?(path)

        out.puts("words: read #{Edition.name_of(Edition.of(path))} in #{path}; nothing to build, " \
                 "a lookup reads the dictionary's own files#{accepted_clause(accepted)}")
        0
      end

      # Fetches a dictionary, or unpacks one from an archive already downloaded, and says what it did.
      def install(name, out:, archive: nil, accepted: [])
        directory = Data.install(name, archive)
        from = archive ? " from #{archive}" : ""

        out.puts("words: installed #{Data.release(name).name}#{from} in #{directory}#{accepted_clause(accepted)}")
        0
      end
    end
  end
end
