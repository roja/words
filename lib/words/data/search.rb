# frozen_string_literal: true

module Words
  module Data

    # The order a search for a dictionary tries directories in, and the release a user installed on
    # purpose.
    #
    # A dictionary the user installed with `words data install` is a choice, and it stands until
    # another one is made: a data gem installed afterwards does not take it away, so the same machine
    # answers the same way before and after. A program that pins an edition reads only directories
    # that hold it, because a synset id names a byte offset in one edition's data file and reading
    # another edition in its place would answer with another word.
    module Search

      class << self

        # Every directory a dictionary may have been placed in, for the search a dictionary path of
        # :search makes: the one a user chose, then the editions the installed data gems carry,
        # newest version first, then the ones this version installs, then any other the user put
        # there by hand. A pin considers all of them, so a pin of an older edition reads the data
        # gem version that carries it even when a newer one is installed.
        #
        # @param [Symbol, nil] pinned The edition to keep, or nil for every directory.
        # @return [Array<String>] The directories, in the order they are tried.
        def directories(pinned = nil)
          candidates = candidates()
          return candidates if pinned.nil?

          candidates.select { |directory| edition_here(directory) == pinned }
        end

        # The release a user installed on purpose, or nil when they installed none.
        #
        # @return [String, nil] The name of the release, or nil.
        def choice
          root = Data.home
          return nil if root.nil?

          path = File.join(root, CHOICE_FILE)
          return nil unless File.file?(path)

          name = File.read(path).strip
          RELEASES.key?(name) ? name : nil
        rescue SystemCallError, IOError
          nil
        end

        # The directory the release a user installed on purpose is read from, or nil when they
        # installed none or it is no longer there.
        #
        # @return [String, nil] The directory, or nil.
        def chosen_directory
          name = choice
          return nil if name.nil?

          path = Data.directory(Data.release(name))
          File.directory?(path) ? path : nil
        rescue BadWordnetDataset
          nil
        end

        # The edition the dictionary in a directory holds, or nil when it holds none this version can
        # read. A pin reads only the directories this answers for it, so a dictionary of another
        # edition is passed over rather than answered from.
        #
        # @param [String] directory A directory a dictionary may be in or hold.
        # @return [Symbol, nil] The edition.
        def edition_here(directory)
          [directory, File.join(directory, "dict")].each do |candidate|
            next unless File.exist?(File.join(candidate, "data.noun"))

            return Edition.of(candidate)
          end
          nil
        rescue BadWordnetDataset
          nil
        end

        # Records the release a user installed on purpose, so that it is read before a data gem from
        # then on. The file is written whole and moved into place, so a reader meets the old choice
        # or the new one rather than half of either, and it is made exclusively: the data directory
        # can be one another account writes in, and a link planted at the name would otherwise be
        # written through, into a file elsewhere.
        #
        # @param [String] name The name of the release.
        # @return [nil]
        def record_choice(name)
          root = Data.home
          return nil if root.nil?

          IndexCache.write_whole(File.join(root, CHOICE_FILE)) { |file| file.write("#{name}\n") }
          nil
        end

        private

        def candidates
          chosen = chosen_directory
          packed = DataGem.directories
          root = Data.home&.then { |path| File.join(path, "wordnet") }
          return [chosen, *packed].compact.uniq if root.nil?

          ([chosen, *packed, root] + placed(root)).compact.uniq
        end

        # Every directory under the data directory that holds a dictionary: the releases this version
        # installs, and any other a user put there by hand, each as the copy a reader is given in it.
        def placed(root)
          known = RELEASES.values.select(&:dictionary?).map { |release| File.join(root, release.directory) }
          (known + Dir.glob(File.join(root, "*")).sort).map { |path| Pointer.live(path) }
        end

      end

    end
  end
end
