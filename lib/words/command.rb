# frozen_string_literal: true

module Words

  # The command line behind the `words` executable: it fetches a dictionary, so that the gem
  # answers without a WordNet install of the user's own.
  module Command

    # What the command prints when it is asked how to be used, or given something it does not know:
    # the shapes it takes, and the editions it fetches.
    USAGE = <<~USAGE.freeze
      usage: words data install [EDITION]   fetch a dictionary, with its licence notice
             words data path                print where dictionaries are kept
             words data list                print the dictionaries this version fetches
             words version                  print the version

      The dictionaries: #{Data::RELEASES.keys.join(', ')}.
      WORDS_DATA_DIR names the directory dictionaries are kept in.
    USAGE

    class << self

      # Runs the command line.
      #
      # @param [Array<String>] arguments The arguments as given.
      # @param [IO] out Where the answer is written.
      # @param [IO] err Where a complaint is written.
      # @return [Integer] The exit status.
      def run(arguments, out: $stdout, err: $stderr)
        case arguments.first
        when nil, "-h", "--help", "help" then help(out)
        when "-v", "--version", "version" then version(out)
        when "data" then data(arguments.drop(1), out: out, err: err)
        else unknown("words: no such command: #{arguments.first}", err: err)
        end
      end

      private

      def help(out)
        out.puts(USAGE)
        0
      end

      def version(out)
        out.puts(VERSION)
        0
      end

      def data(arguments, out:, err:)
        case arguments.first
        when nil, "-h", "--help", "help" then help(out)
        when "path" then path(out)
        when "list" then list(out)
        when "install" then install(arguments[1], out: out, err: err)
        else unknown("words data: no such command: #{arguments.first}", err: err)
        end
      end

      def path(out)
        out.puts(Data.home.to_s)
        0
      end

      def list(out)
        Data::RELEASES.each_value { |release| out.puts("#{release.directory}\t#{release.name}") }
        0
      end

      def install(name, out:, err:)
        name ||= Data::RELEASES.keys.first
        release = Data.release(name)

        out.puts(install_report(name, release))
        0
      rescue BadWordnetDataset => e
        err.puts("words data install: #{e.message}")
        1
      end

      # What an install says it did: a dictionary already installed is not fetched again, and the
      # line that says what is being fetched is not printed for a fetch that never happens.
      #
      # @param [String, nil] name The release named on the command line, or nil for the default.
      # @param [Release] release The release.
      # @return [String] The line.
      def install_report(name, release)
        return "#{release.name} is already installed in #{Data.directory(release)}" if Data.installed?(release)

        "fetching #{release.name} from #{release.url}\ninstalled #{release.name} in #{Data.install(name)}"
      end

      def unknown(complaint, err:)
        err.puts(complaint)
        err.puts(USAGE)
        2
      end

    end

  end

end
