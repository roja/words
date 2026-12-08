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
             words data list                print the dictionaries this machine has, with their editions
             words edition                  print the edition and the directory a lookup reads
             words version                  print the version

      The dictionaries: #{Data::RELEASES.values.select(&:dictionary?).map(&:directory).join(', ')}.
      The other datasets: #{Data::RELEASES.values.reject(&:dictionary?).map(&:directory).join(', ')}.
      `words data install evocation` fetches the human judgements a sense's #evocations are read
      from; no dictionary is replaced or chosen by it.
      WORDS_DATA_DIR names the directory dictionaries are kept in.
      WORDS_EDITION pins the edition to read: #{Edition::ALIASES.keys.join(', ')}.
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
        when "edition" then edition(out, err: err)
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

      # The dictionaries this machine has, each with the edition it holds and whether it is
      # installed: a program that stores synset ids needs to know which edition it is reading, and
      # the data gem carries one this version does not fetch.
      def list(out)
        Data::RELEASES.each_value { |release| out.puts(list_line(release)) }
        out.puts(data_gem_line) unless Data::DataGem.directory.nil?
        0
      end

      # One release this version fetches, with the name it answers to and whether it is installed
      # here.
      def list_line(release)
        state = Data.installed?(release) ? "installed" : "not installed"
        "#{release.directory}\t#{release.name}\t#{state}"
      end

      # The edition the data gem carries, which this version does not fetch and a machine may have
      # without knowing it.
      def data_gem_line
        packed = Data::DataGem.directory
        "#{Data::DataGem::NAME}\t#{Edition.name_of(Data::Search.edition_here(packed))}\tinstalled"
      end

      # The edition and the directory a lookup reads, so that a program can say which answers it
      # holds before it reads any, and so that an id stored from one edition is not read as another's.
      def edition(out, err:)
        path = Wordnet.locate_wordnet(:search)
        return no_dictionary_installed(err) if path.nil?

        out.puts("#{Edition.name_of(Edition.of(path.to_s))}\t#{path}")
        0
      rescue BadWordnetDataset => e
        err.puts("words edition: #{e.message}")
        1
      end

      # What `words edition` says when no dictionary is installed at all: what to run, rather than a
      # blank answer a program would read as an edition.
      def no_dictionary_installed(err)
        err.puts("words edition: no dictionary is installed. Fetch one with `words data install`, or install " \
                 "the data gem with `gem install #{Data::DataGem::NAME}` for Open English WordNet.")
        1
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
