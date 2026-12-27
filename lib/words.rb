# frozen_string_literal: true

# Standard library includes
require "pathname"

# Local includes
require File.join(File.dirname(__FILE__), "words", "version.rb")
require File.join(File.dirname(__FILE__), "words", "deprecation.rb")
require File.join(File.dirname(__FILE__), "words", "edition.rb")
require File.join(File.dirname(__FILE__), "words", "frames.rb")
require File.join(File.dirname(__FILE__), "words", "data.rb")
require File.join(File.dirname(__FILE__), "words", "command.rb")
require File.join(File.dirname(__FILE__), "words", "build_wordnet.rb")
require File.join(File.dirname(__FILE__), "words", "evocations.rb")
require File.join(File.dirname(__FILE__), "words", "homographs.rb")
require File.join(File.dirname(__FILE__), "words", "morphology.rb")
require File.join(File.dirname(__FILE__), "words", "sense_table.rb")
require File.join(File.dirname(__FILE__), "words", "sense_index.rb")
require File.join(File.dirname(__FILE__), "words", "index_cache.rb")
require File.join(File.dirname(__FILE__), "words", "taxonomy_depth.rb")
require File.join(File.dirname(__FILE__), "words", "dictionary_index.rb")
require File.join(File.dirname(__FILE__), "words", "lexicon_walk.rb")
require File.join(File.dirname(__FILE__), "words", "index_places.rb")

# A pure Ruby interface to WordNet: a word's senses, the definitions and examples they carry, and
# the relations between them, read out of the dictionary's own data files.
module Words

  # The connectors this version ships, by the name a caller opens one with, and the file each is
  # loaded from: a connector is required when one is asked for rather than when the gem loads.
  SUPPORTED_CONNECTIORS = Dir[File.join(File.dirname(__FILE__), "wordnet_connectors",
                                        "*_wordnet_connection.rb")].each_with_object({}) do |file, connectors|
    connectors[File.basename(file).split("_").first.to_sym] = file
  end.freeze

  # The names a caller may open a connector with although this version ships no such reader, and the
  # reader that answers each. `:tokyo` named the Tokyo Cabinet backend, which went with the version
  # 1.0 release along with the dependency that drove it. The pure backend answers the same senses, so
  # the name is an alias rather than an error, and it is answered without a warning: a program that
  # reads its dictionary through it has nothing to change.
  CONNECTOR_ALIASES = { tokyo: :pure }.freeze

  # Where a dictionary is looked for on a machine that has one installed, in the order tried. A
  # dictionary somewhere else is named when it is opened, or kept in the data directory with
  # `words data install`.
  # Where a dictionary installed by the system is found, in the order it is looked for. The
  # Homebrew formula has moved to 3.1 and to Apple Silicon's prefix, so both sit beside the 3.0
  # path it used to install under.
  DEFAULT_WORDNET_LOCATIONS = ["/usr/share/wordnet/", "/usr/local/share/wordnet/", "/usr/local/WordNet-3.0/",
                               "/opt/WordNet-3.0/", "/opt/wordnet/", "/opt/local/share/WordNet-3.0/",
                               "/opt/homebrew/share/wordnet/", "/opt/homebrew/Cellar/wordnet/3.1/",
                               "/usr/local/Cellar/wordnet/3.1/", "/usr/local/Cellar/wordnet/3.0/"].freeze

  # Raised when a connector is named that this version does not ship.
  class BadWordnetConnector < RuntimeError; end
  # Raised when a dictionary is missing, is not an edition this version reads, or cannot be
  # fetched or written.
  class BadWordnetDataset < RuntimeError; end
  # Raised when a lookup is made before a dictionary is opened.
  class NoWordnetConnection < RuntimeError; end

  # What a lookup raises while the dictionary is closed, which names the call that opens one.
  NOT_CONNECTED = "There is presently no connection to wordnet. Open one with Words::Wordnet.new, " \
                  "and close it with #close! when it is done."

  # A connection to one WordNet dictionary, and the lookups made through it: a word's homographs, a
  # synset by its id, the base form of an inflected word, and the lemmas of a synset.
  class Wordnet

    # The walk of the whole lexicon: every synset of a part of speech, and every lemma of its index.
    include LexiconWalk

    # The reader this dictionary is read through.
    #
    # @return [PureWordnetConnection] The connection.
    attr_reader :wordnet_connection

    # Opens a dictionary.
    #
    # @param [Symbol] connector_type The reader to read it with: :pure, which is the one reader
    #   this version ships, or :tokyo, an accepted name for it.
    # @param [String, Array<String>, Symbol] wordnet_path The directory the dictionary's data files
    #   are in, or :search to look for one where dictionaries are normally installed and in the
    #   user's data directory.
    # @param [String, Symbol] data_path The directory a built dataset is looked for in, or :default
    #   for the one inside the gem directory. A path is no longer read, and says so once: the reader
    #   reads the dictionary's own files.
    # @raise [BadWordnetConnector] If the connector named is not one this version ships.
    # @raise [BadWordnetDataset] If there is no dictionary to open.
    def initialize(connector_type = :pure, wordnet_path = :search, data_path = :default, edition: nil)

      # The edition a program pins is read, and no other: an id a program stores names a byte offset
      # in one edition's data file, so reading another edition in its place would answer with another
      # word. A pin that reads nothing installed is an error rather than a fallback.
      pinned = edition.nil? ? Edition.pinned : Edition.named(edition)
      wordnet_path = Wordnet.locate_wordnet(wordnet_path, pinned)

      # Check and specify useful paths
      warn_about_dataset_path(data_path)
      data_path = (if data_path == :default
                     Pathname.new(File.join(File.dirname(__FILE__), "..",
                                            "data"))
                   else
                     Pathname.new(data_path)
                   end)

      # The connector reads the dictionary, so it is imported only when one is asked for (the
      # reason this is done dynamically is to reduce loadtime), and the object is built from it
      @wordnet_connection = connector(connector_type).new(data_path, wordnet_path)

    end

    # Locates the set of homographs within wordnet specific to the term entered. A term the
    # dictionary does not hold is looked for again as an inflected form: "mice" finds "mouse". An
    # inflected form is answered in every part of speech it can be read in, so "dogs" finds the
    # noun's senses and the verb's.
    #
    # @param [String] term The word wanted, in any case and with spaces or underscores.
    # @return [Homographs, nil] The word's homographs, or nil when the dictionary holds none.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def find(term)

      raise NoWordnetConnection, NOT_CONNECTED unless connected?
      homographs = @wordnet_connection.homographs(term)
      Homographs.new(homographs, @wordnet_connection) unless homographs.nil?

    end

    # The edition of the dictionary this object reads, so that a program can say which answers it
    # holds, and check a stored id against the edition it came from.
    #
    # @return [Symbol, nil] The edition, such as :princeton_30 or :oewn_2025, or nil when closed.
    def edition

      @wordnet_connection&.edition

    end

    # The name of the edition this object reads, for a person to read.
    #
    # @return [String] The name, or a phrase for none.
    def edition_name

      Edition.name_of(edition)

    end

    # The directory the dictionary is read from.
    #
    # @return [Pathname, nil] The directory, or nil when closed.
    def dictionary_path

      @wordnet_connection&.wordnet_path

    end

    # Locates a synset by its sense key, without looking a word up first. The key is the name
    # WordNet gives a sense, and it survives from one edition to the next, where a synset id names
    # a byte offset in one edition's data file. The sense answers the lemma the key names.
    #
    # @param [String] sense_key The sense key, such as "mouse%1:05:00::", in any case.
    # @return [Synset, nil] The synset, or nil when the dictionary holds no sense key of that name.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    # @raise [BadWordnetDataset] If the dictionary ships no sense index.
    def sense(sense_key)

      raise NoWordnetConnection, NOT_CONNECTED unless connected?
      synset_hash = @wordnet_connection.sense(sense_key)
      return nil if synset_hash.nil?

      Synset.new(synset_hash["synset_id"], @wordnet_connection, nil, synset_hash,
                 lemma: SenseIndex.lemma_in_key(sense_key))

    end

    # Locates a synset by its id, without looking a word up first.
    #
    # An id names a byte offset in one edition's data file, and the same id names another synset, or
    # none, in another edition. An id no synset begins at is refused with the edition named, rather
    # than answered with nil: a program that stores ids reads an id it cannot resolve as a fault,
    # and a nil is what it mishandles.
    #
    # @param [String] synset_id The id of the synset wanted, such as "n02139199".
    # @return [Synset] The synset.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    # @raise [BadWordnetDataset] If no synset of this edition begins at that id.
    def synset(synset_id)

      raise NoWordnetConnection, NOT_CONNECTED unless connected?
      synset_hash = @wordnet_connection.synset(synset_id)
      return Synset.new(synset_id, @wordnet_connection, nil, synset_hash) unless synset_hash.nil?

      raise BadWordnetDataset, "no synset begins at #{synset_id} in #{edition_name}, which is the " \
                               "edition this dictionary reads. An id names a byte offset in the data " \
                               "file of the edition it came from, and editions do not share them."
    end

    # Returns the base form of a word: the form the dictionary holds, where the word entered is an
    # inflection of it. A word the dictionary holds is its own base form. Where it holds none, a
    # form an exception list names is preferred to one the rules of detachment make, and among the
    # rules a longer ending before a shorter one, as WordNet's own tools prefer them: "was" is
    # "be", "has" is "have" and "does" is "do".
    #
    # @param [String] term The word to lemmatize, in any case.
    # @return [String, nil] The base form the dictionary holds, or nil when it holds none.
    # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def lemmatize(term)

      raise NoWordnetConnection, NOT_CONNECTED unless connected?
      homographs = @wordnet_connection.homographs(term)
      homographs["lemma"] unless homographs.nil?

    end

    # Returns the type of the current wordnet connection.
    #
    # @return [Symbol] The current wordnet connection type. Currently supported :pure.
    def connection_type

      @wordnet_connection.connection_type

    end

    # The directory the dictionary is read from.
    #
    # @return [Pathname, nil] The path to the wordnet collection currently in use. Returns nil if unknown.
    def wordnet_path

      @wordnet_connection.wordnet_path

    end

    # The directory a built dataset is looked for in, which the pure reader does not use.
    #
    # @return [Pathname, nil] The path to the data directory currently in use. Returns nil if unknown.
    def data_path

      @wordnet_connection.data_path

    end

    # Causes the current connection to wordnet to be closed.
    #
    def close!

      @wordnet_connection.close!

    end

    # Causes the connection specified within the wordnet object to be reopened if currently closed.
    #
    def open!

      @wordnet_connection.open!

    end

    # Returns the current connection status of the wordnet object.
    #
    # @return [true, false] The current connection status of the wordnet object.
    def connected?

      @wordnet_connection.connected?

    end

    # Whether evocations are available: whether Princeton's evocation release has been fetched with
    # `words data install evocation`. It answers this rather than a constant because a program
    # written in 2010 guards its use of evocations with it, and one that has not fetched the release
    # is told what to run the first time it asks a sense for them.
    #
    # @return [true, false] Whether a sense can answer its evocations on this machine.
    def evocations?

      Data::Evocation.installed?

    end

    # Provides a textual description of the current connection state of the Wordnet object.
    #
    # @return [String] A description of the connection's state, such as "Words not connected" or
    #   "Words running in pure mode using wordnet files found at /opt/wordnet".
    def to_s

      # Return a description of the connector
      !connected? ? "Words not connected" : @wordnet_connection.to_s

    end

    # The directory a dictionary is found in, looking in the directories given: a path of :search
    # tries where dictionaries are normally installed, and then the ones this version fetched into
    # the user's own data directory.
    #
    # @param [String, Array<String>, Symbol] base_dirs A directory, some directories, or :search to
    #   look where dictionaries are normally installed and in the user's data directory.
    # @param [Symbol, nil] pinned The edition to read, or nil for whichever a search finds first.
    # @return [Pathname, nil] The directory the dictionary's data files are in, or nil when none of
    #   the directories given holds one.
    # @raise [BadWordnetDataset] If an edition is pinned and no installed dictionary holds it.
    def self.locate_wordnet(base_dirs, pinned = nil)

      pinned ||= Edition.pinned
      found = locate(base_dirs, pinned)
      return found unless found.nil? && pinned && base_dirs == :search

      raise BadWordnetDataset, pinned_not_installed_message(pinned)
    end

    # The directory a search finds, or nil.
    def self.locate(base_dirs, pinned)
      pinned ||= Edition.pinned
      directories = directories_to_try(base_dirs)
      directories = directories.select { |dir| Data::Search.edition_here(dir) == pinned } unless pinned.nil?
      directories.each do |dir|
        found = dictionary_in(dir)
        return found unless found.nil?
      end

      nil
    end
    private_class_method :locate

    # What a pinned edition that reads nothing installed says: which edition was wanted, and how to
    # install it, since falling back to another edition would be the silent switch the pin prevents.
    # The advice names the data gem version that carries an Open English WordNet edition, since the
    # newest one carries another edition, or the release a user can unpack and name.
    def self.pinned_not_installed_message(edition)
      wanted = Edition.name_of(edition)

      "no #{wanted} dictionary is installed, and that edition is pinned, so no other edition is " \
        "read in its place. #{pinned_install_advice(edition)} Or unset WORDS_EDITION to read " \
        "whichever edition is installed."
    end
    private_class_method :pinned_not_installed_message

    # How to get a copy of a pinned edition that is not installed, in the words of the refusal. The
    # data gem's version moves with the edition it carries, so keeping an older one is a version of
    # its own rather than the gem as it stands.
    PINNED_ADVICE = {
      oewn_2025: "To keep a copy of 2025, install `words-data-oewn` version 2025.1.0 with `gem " \
                 "install #{Data::DataGem::NAME} -v 2025.1.0`, or unpack the 2025 release yourself " \
                 "and name the directory it is unpacked in.",
      oewn_2026: "Install it with `gem install #{Data::DataGem::NAME}`, which carries 2026, or " \
                 "unpack the 2026 release yourself and name the directory it is unpacked in.",
      princeton_31: "Unpack a copy of Princeton WordNet 3.1 yourself and name the directory it is " \
                    "unpacked in."
    }.freeze

    # How to get a copy of the pinned edition, in the words of the refusal.
    def self.pinned_install_advice(edition)
      PINNED_ADVICE.fetch(edition) do
        "Install one with `words data install princeton-3.0`, or unpack a copy yourself and name " \
          "the directory it is unpacked in."
      end
    end
    private_class_method :pinned_install_advice

    private

    # Version 0.4.6 documented the third argument of `Words::Wordnet.new` as the path of a built
    # Tokyo Cabinet dataset. This version reads the dictionary's own files and names the dictionary
    # as the second argument, so a program that passed the old one is told once where it went.
    #
    # @param [String, Symbol] data_path The directory a built dataset was looked for in.
    # @return [nil] Nothing.
    def warn_about_dataset_path(data_path)

      return nil if data_path == :default

      Deprecation.warn_once("the third argument of Words::Wordnet.new, the path of a built dataset, " \
                            "is no longer read: this version reads the dictionary's own files, and " \
                            "the dictionary is named as the second argument")

    end

    # The connector class a name asks for. The Tokyo Cabinet backend went with the version 1.0
    # release, and `:tokyo` is kept as an accepted name for the backend that answers in its place: it
    # was a choice of how to read the dictionary, not of what to ask of it, and the pure backend
    # answers the same senses, so a program written in 2010 goes on working without being told
    # anything it would have to act on.
    #
    # @param [Symbol] connector_type The connector a program asked for.
    # @return [Class] The connector class.
    # @raise [BadWordnetConnector] If the connector is not one this version has.
    def connector(connector_type)

      connector_type = CONNECTOR_ALIASES.fetch(connector_type, connector_type)

      unless SUPPORTED_CONNECTIORS.include? connector_type
        raise BadWordnetConnector,
              "You specified an unsupported wordnet connector type. Supported connectors are: " \
              "#{SUPPORTED_CONNECTIORS.keys}"
      end

      require SUPPORTED_CONNECTIORS[connector_type]

      Words.const_get(constant_of(SUPPORTED_CONNECTIORS[connector_type]))

    end

    # The name of the class a connector's file holds: PureWordnetConnection for
    # pure_wordnet_connection.rb.
    def constant_of(path)

      File.basename(path, ".rb").gsub(/(^|_)(.)/) { ::Regexp.last_match(2).upcase }

    end

    # The directories a search looks in, in the order it looks: the ones named, or the dictionary
    # this version fetched or a data gem carries, and then the ones the system installed.
    #
    # A copy the user asked for comes first, so a fetch or a data gem is read rather than a
    # dictionary the system installed years ago, and the system's own is the fallback that makes
    # the gem work on a machine where nothing was fetched.
    #
    # @param [Array<String>, :search] base_dirs The directories named, or :search for the order.
    # @return [Array<String>] The directories, in the order they are tried.
    def self.directories_to_try(base_dirs)

      return [base_dirs].flatten unless base_dirs == :search

      Data.directories + DEFAULT_WORDNET_LOCATIONS

    end

    # The dictionary in one directory, or in the dict directory under it, or nil when neither
    # holds one.
    def self.dictionary_in(dir)

      [dir, File.join(dir, "dict")].each do |candidate|
        path = Pathname.new(candidate)
        return path if path.join("data.noun").exist?
      end

      nil

    end
    private_class_method :directories_to_try, :dictionary_in

  end

end
