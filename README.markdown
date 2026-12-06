# Words - A fast, easy to use interface to WordNet® with cross ruby distribution compatibility. #

## About ##

Words implements a fast interface to [Wordnet®](http://wordnet.princeton.edu) in pure Ruby, over the dictionary files WordNet® itself ships. It has no compiled extension and no runtime dependency, and the lookup index it reads is built from whichever dictionary you point it at.

* Version 0.2 Introduced Pure Ruby Backend
* Version 0.3 Introduced Evocation Support (see examples & below) as developed by the [Wordnet® Evocation Project](http://wordnet.cs.princeton.edu/downloads/evocation/release-0.4/README.TXT) 
* Version 0.4 Substantial performance increase in pure mode (now faster at some things than the tokyo backend) and simplification of use! Full refactoring. Move to RSpec for testing. API CHANGES: Words::Words -> Words::Wordnet, close -> close!, connected -> connected? and evocations_enabled? -> evocations?

Documentation: [Yardoc Live](http://yardoc.org/docs/roja-words)

## Pre-Installation ##

First ensure you have a copy of the wordnet data files. This is generally available from your Linux/OSX package manager:

    #Ubuntu
    sudo apt-get install wordnet-base
    
    #Fedora/RHL
    sudo yum update wordnet

    #OSX HomeBrew
    sudo brew install wordnet
    
    #MacPorts
    sudo port install wordnet
    
or you can simply download and install (Unix/OSX):

	wget http://wordnetcode.princeton.edu/3.0/WNdb-3.0.tar.gz
	sudo mkdir /usr/local/share/wordnet
	sudo tar -C /usr/local/share/wordnet/ -xzf WNdb-3.0.tar.gz
	
or (Windows)

	Download http://wordnetcode.princeton.edu/3.0/WNdb-3.0.tar.gz
	Unzip

        # due to the way windows tends not to have a folder for things you will
        # have to specify the location of the wordnet files when using the gem

## GEM Installation ##

After this it should be just a gem to install. For those of you with old rubygems versions first:

    gem install gemcutter  # These two steps are only necessary if you haven't
    gem tumble             # yet installed the gemcutter tools
    
Otherwise and after it's simply:

	gem install words
	
Then your ready to rock and roll. :)

## Usage ##

Heres a few little examples of using words within your programs.

    require 'rubygems'
    require 'words'
    
    data = Words::Wordnet.new

    # to specify a wordnet path Words::Wordnet.new(:pure, '/path/to/wordnet')

    # The dictionary may be Princeton WordNet 3.0 or 3.1, or Open English WordNet. Its edition
    # is read from the dictionary itself, and an edition this gem does not know is refused
    # rather than guessed at. The lookup index is built from the dictionary's own files the
    # first time it is opened, and kept under ~/.cache/words after that.

    # play with connections
    data.connected? # => true
    data.close!
    data.connected? # => false
    data.open!
    data.connected? # => true
    data.connection_type # => :pure

    # locate a word
    lemma = data.find("bat")
    
    lemma.to_s # => bat, noun/verb
    lemma.available_pos.inspect # => [:noun, :verb]
    
    lemma.synsets(:noun) # => array of synsets which represent nouns of the lemma bat
    # or
    lemma.nouns # => array of synsets which represent nouns of the lemma bat
    lemma.noun_ids # => array of synsets ids which represent nouns of the lemma bat
    lemma.verbs? #=> true
    
    # specify a sense
    sense = lemma.nouns.last
    sense2 = lemma.nouns[2]
    
    sense.gloss # => a club used for hitting a ball in various games
    sense.definition # => a club used for hitting a ball in various games
    sense.examples # => []
    sense2.words # => ["cricket bat", "bat"]
    sense2.lexical_category # => :noun_artifact
    sense2.lexical_description # => a description of the lexical meaning of the synset
    sense.relations.first # => "Semantic hypernym relation between n02806379 and n03053474"

    sense.relations(:hyponym) # => Array of hyponyms associated with the sense
    # or
    sense.hyponyms # => Array of hyponyms associated with the sense
    sense.hyponyms? # => true
    
    sense.relations.first.is_semantic? # => true
    sense.relations.first.source_word # => nil
    sense.relations.first.destination # => the synset of n03053474
    
    sense.derivationally_related_forms.first.is_semantic? # => false
    sense.derivationally_related_forms.first.source_word # => "bat"
    sense.derivationally_related_forms.first.destination_word # => "bat"
    sense.derivationally_related_forms.first.destination # => the synset of v01413191

    # reach a synset by its id, without looking a word up first
    synset = data.synset("n02806379")
    synset.words # => ["bat"]
    synset.definition # => a club used for hitting a ball in various games

    # an inflected form reaches the word it comes from, through the dictionary's own exception
    # lists and WordNet's rules for regular endings
    data.find("mice").lemma # => "mouse"
    data.lemmatize("mice") # => "mouse"

    # the key that names a sense, and how often it was tagged in the semantic concordance (the
    # counts below are Princeton WordNet 3.0's; an edition that carries none answers zero)
    synset.sense_keys # => ["bat%1:06:00::"]
    synset.sense_key("bat") # => "bat%1:06:00::"
    synset.frequency # => 0
    data.find("mouse").frequency # => 21

    data.close!
    
These and more examples are available from within the examples.rb file!        

## Note on Patches/Pull Requests ##
 
* Fork the project.
* Make your feature addition or bug fix.
* Add tests for it. This is important so I don't break it in a
  future version unintentionally.
* Commit, do not mess with rakefile, version, or history.
  (if you want to have your own version, that is fine but bump version in a commit by itself I can ignore when I pull)
* Send me a pull request. Bonus points for topic branches.

## Copyright ##

Copyright (c) 2010 Roja Buck. See LICENSE for details.
