# frozen_string_literal: true

module Words
  module Data

    # A dataset that can be fetched: where it comes from, the digest the archive must have, the
    # directory inside the archive its files sit in, and the notice it travels with.
    #
    # A release is either a dictionary, which a lookup reads, or a dataset a call reads on its own,
    # which is `kind: :evocation`: the second carries no licence of its own, keeps its own files
    # rather than data files, and is not a dictionary a search may find.
    Release = Struct.new(:name, :url, :sha256, :directory, :archive_directory, :licence, :attribution,
                         :kind, :required_files, :notice_member, keyword_init: true) do

      # Whether a lookup reads this release, which is what makes it a dictionary a search finds and
      # an install records as the user's choice.
      def dictionary?
        (kind || :dictionary) == :dictionary
      end

    end

    # The dictionaries this version fetches. A release is named after the directory it is kept in,
    # so that the directory a fetch writes is the directory a search finds.
    RELEASES = {
      "princeton-3.0" => Release.new(
        name: "Princeton WordNet 3.0",
        url: "https://wordnetcode.princeton.edu/3.0/WordNet-3.0.tar.gz",
        sha256: "640db279c949a88f61f851dd54ebbb22d003f8b90b85267042ef85a3781d3a52",
        directory: "princeton-3.0",
        archive_directory: "WordNet-3.0/dict",
        licence: "WordNet-3.0/LICENSE",
        kind: :dictionary,
        attribution: "Princeton WordNet 3.0, Copyright 2006 by Princeton University. Distributed " \
                     "under the WordNet licence, reproduced verbatim in LICENSE beside this notice."
      ),
      # Princeton's evocation release, the human judgements about how close two senses are. It is
      # fetched and never shipped: the release carries a usage statement rather than a licence, which
      # asks a user to credit the work and grants no right to redistribute it, so the gem carries
      # none of its data and the notice travels verbatim as the terms it is read under.
      "evocation" => Release.new(
        name: "Princeton Evocation Data 0.4",
        url: "https://wordnet.cs.princeton.edu/downloads/evocation.zip",
        sha256: "ce97da0cf459f1c603f69210d749204d3cabb4bfdb3af922bdab304fefa640b6",
        directory: "evocation",
        archive_directory: "evocation/release-0.4",
        kind: :evocation,
        required_files: %w[controlled.synsets controlled.standard README.TXT],
        notice_member: "evocation/release-0.4/README.TXT",
        attribution: "Princeton Evocation Data 0.4, by Jordan Boyd-Graber, Christiane Fellbaum, " \
                     "Daniel Osherson and Robert Schapire. The release carries a usage statement " \
                     "rather than a licence: it asks that the data not be passed off as another's " \
                     "work and that published use cite \"Adding Dense, Weighted Connections to " \
                     "WordNet\". It travels verbatim in README.TXT beside these files."
      )
    }.freeze

  end
end
