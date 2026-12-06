# coding: utf-8

# Standard library includes
require 'pathname'

# Local includes
require File.join(File.dirname(__FILE__), 'words', 'version.rb')
require File.join(File.dirname(__FILE__), 'words', 'deprecation.rb')
require File.join(File.dirname(__FILE__), 'words', 'data.rb')
require File.join(File.dirname(__FILE__), 'words', 'command.rb')
require File.join(File.dirname(__FILE__), 'homographs.rb')
require File.join(File.dirname(__FILE__), 'morphology.rb')
require File.join(File.dirname(__FILE__), 'sense_index.rb')
require File.join(File.dirname(__FILE__), 'edition.rb')
require File.join(File.dirname(__FILE__), 'index_cache.rb')
require File.join(File.dirname(__FILE__), 'dictionary_index.rb')

# The Words gem namespace. Within this we offer a number of classes to facilitate useful interaction with words and language. Currently this largly consists of Words::Wordnet which offers simple wordnet access.
module Words

    # We identify each wordnet connector installed and there paths
  SUPPORTED_CONNECTIORS = Dir[File.join(File.dirname(__FILE__), 'wordnet_connectors', '*_wordnet_connection.rb')].inject(Hash.new) { |connectors, connection_file| connectors[ File.basename(connection_file).split('_').first.to_sym ] = connection_file; connectors }
    # An array of tippical wordnet install locations (if you have a standard install somewhere else please open as an issue in github so we can improve!)
  DEFAULT_WORDNET_LOCATIONS = ['/usr/share/wordnet/', '/usr/local/share/wordnet/', '/usr/local/WordNet-3.0/', '/opt/WordNet-3.0/', '/opt/wordnet/', '/opt/local/share/WordNet-3.0/', '/usr/local/Cellar/wordnet/3.0/']

    # Exception to indicate that the wordnet connector specified is not currently available/supported.
  class BadWordnetConnector < RuntimeError; end
    # Exception to indicate that there is a problem connecting to a specified wordnet dataset.
  class BadWordnetDataset < RuntimeError; end
    # Exception to indicate that there is not currently a connection to wordnet and thus any request cannot be fulfilled.
  class NoWordnetConnection < RuntimeError; end

    # The wordnet class provides a control come interface for interaction with the wordnet dataset of your choice. It creates a connection, based on specified paramaters, to a wordnet dataset and provides
    # the means to interigate that dataset. In addition it provides control and information about that wordnet connection.
  class Wordnet

  ## Returns the underlying wordnet connection object.
  #
  # @return [PureWordnetConnection, TokyoWordnetConnection] the underlying wordnet connection object.
    attr_reader :wordnet_connection

  # Constructs a new wordnet connection object.
  #
  # @param [Symbol] connector_type Specifies the connector type or mode desired. The supported connector is :pure, and :tokyo, which this version answers with :pure.
  # @param [String, Symbol] wordnet_path Specifies the directory within which the wordnet dictionary can be found. It can be set to :search to attempt to locate wordnet automatically.
  # @param [String, Symbol] data_path Specifies the directory within which constructed datasets can be found. It can be set to :default to use the standard location inside the gem directory.
  # @return [Wordnet] The wordnet connection object.
  # @raise [BadWordnetConnector] If an invalid connector type is provided.
    def initialize(connector_type = :pure, wordnet_path = :search, data_path = :default)

        # Check and specify useful paths
      wordnet_path = Wordnet::locate_wordnet(wordnet_path)
        data_path = (data_path == :default ? Pathname.new(File.join(File.dirname(__FILE__), '..', 'data')) : Pathname.new(data_path))

        # The connector reads the dictionary, so it is imported only when one is asked for (the
        # reason this is done dynamically is to reduce loadtime), and the object is built from it
      @wordnet_connection = connector(connector_type).new(data_path, wordnet_path)

    end

  # Locates the set of homographs within wordnet specific to the term entered. A term the
  # dictionary does not hold is looked for again as an inflected form: "mice" finds "mouse". An
  # inflected form is answered in every part of speech it can be read in, so "dogs" finds the
  # noun's senses and the verb's.
  #
  # @param [String] term The specific term that is desired from within wordnet. This is caps insensative & we do a small amount of cleanup.
  # @return [Homographs] An object encaptulating the homographs of the desired term. If the term cannot be located within wordnet then nil is returned.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def find(term)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?
        homographs = @wordnet_connection.homographs(term)
        Homographs.new(homographs, @wordnet_connection) unless homographs.nil?

    end

  # Locates a synset by its id, without looking a word up first. This is the change
  # danielrekshan contributed in January 2012, folded in here with his credit.
  #
  # @param [String] synset_id The id of the synset wanted, such as "n02139199".
  # @return [Synset, nil] The synset, or nil when the dictionary holds no synset of that id.
  # @raise [NoWordnetConnection] If there is currently no wordnet connection.
    def synset(synset_id)

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?
        synset_hash = @wordnet_connection.synset(synset_id)
        Synset.new(synset_id, @wordnet_connection, nil, synset_hash) unless synset_hash.nil?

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

      raise NoWordnetConnection, "There is presently no connection to wordnet. To attempt to reistablish a connection you should use the 'open!' command on the Wordnet object." unless connected?
        homographs = @wordnet_connection.homographs(term)
        homographs["lemma"] unless homographs.nil?

    end

  # Returns the type of the current wordnet connection.
  #
  # @return [Symbol] The current wordnet connection type. Currently supported :pure.
    def connection_type

      @wordnet_connection.connection_type

    end

  # Returns the path to the wordnet collection currently in use (this may be irrelevent when using the tokyo connector and thus could be nil.)
  #
  # @return [Pathname, nil] The path to the wordnet collection currently in use. Returns nil if unknown.
    def wordnet_path

      @wordnet_connection.wordnet_path

    end

  # Returns the datapath currently in use (this may be irrelevent when using the pure connector and thus could be nil.)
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

  # Whether evocations are available. They were a WordNet 2.x extra drawn from a dataset the
  # project no longer publishes, so this answers false; it stays because callers guard their
  # use of evocations with it.
  #
  # @return [false] Whether evocations are currently available, which here is never.
    def evocations?

      false

    end

  # Provides a textural description of the current connection state of the Wordnet object.
  #
  # @return [String] A textural description of the current connection state of the Wordnet object. e.g. "Words not Connected" or "Words running in pure mode using wordnet files found at /opt/wordnet"
    def to_s

        # Return a description of the connector
      !connected? ? "Words not connected" : @wordnet_connection.to_s

    end

  private

  # The connector class a name asks for. The Tokyo Cabinet backend went with the version 1.0
  # release, so a program that asks for it is answered by the pure backend and told once: it was a
  # choice of how to read the dictionary, not of what to ask of it.
  #
  # @param [Symbol] connector_type The connector a program asked for.
  # @return [Class] The connector class.
  # @raise [BadWordnetConnector] If the connector is not one this version has.
    def connector(connector_type)

      if connector_type == :tokyo

        Deprecation.warn_once(tokyo_connector_message)
        connector_type = :pure

      end

      unless SUPPORTED_CONNECTIORS.include? connector_type
        raise BadWordnetConnector, "You specified an unsupported wordnet connector type. Supported connectors are: #{SUPPORTED_CONNECTIORS.keys}"
      end

      require SUPPORTED_CONNECTIORS[connector_type]

      Words.const_get(File.basename(SUPPORTED_CONNECTIORS[connector_type], '.rb').gsub(/(^|_)(.)/) { $2.upcase })

    end

  # What is said the first time a program asks for the Tokyo Cabinet backend: that it has gone,
  # with the dependency that drove it, and what answers in its place.
  #
  # @return [String] The message.
    def tokyo_connector_message

      "the Tokyo Cabinet backend and its rufus-tokyo dependency were removed in 1.0.0, and the " \
        "pure backend answers in its place; nothing else in your program needs to change"

    end

  # Attempts to locates wordnet given an array of directories to look within. A path of :search
  # tries the usual system install locations first, and then the dictionaries that `words data
  # install` fetched into the user's own data directory.
  #
  # @param [String, Array<String>, Symbol] base_dirs Either a path, array of or the :search symbol. Will attempt to locate wordnet within these specified directories.
  # @return [Pathname, nil] The pathname of the wordnet dictionary files or nil if they can't be located within the passed directorie(s)
    def self.locate_wordnet(base_dirs)

      base_dirs = case base_dirs
      when :search
        DEFAULT_WORDNET_LOCATIONS + Data.directories
      else
        [base_dirs].flatten
      end

        base_dirs.each do |dir|
          [dir, File.join(dir, "dict")].each do |candidate|
            path = Pathname.new(candidate)
              return path if (path + "data.noun").exist?
          end
        end

        return nil

    end

  end

end
