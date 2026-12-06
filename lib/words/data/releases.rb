# frozen_string_literal: true

module Words
  module Data

    # A dictionary that can be fetched: where it comes from, the digest the archive must have, the
    # directory inside the archive its data files sit in, and the notice it travels with.
    Release = Struct.new(:name, :url, :sha256, :directory, :archive_directory, :licence, :attribution,
                         keyword_init: true)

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
        attribution: "Princeton WordNet 3.0, Copyright 2006 by Princeton University. Distributed " \
                     "under the WordNet licence, reproduced verbatim in LICENSE beside this notice."
      )
    }.freeze

  end
end
