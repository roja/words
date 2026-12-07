# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"
require "uri"

module Words
  module Data
    module Oewn

      # A release archive of the edition: fetched, checked against the digest recorded for it, and
      # unpacked into the directory the data gem ships.
      #
      # Nothing is unpacked from an archive whose digest is not the one expected, and nothing is
      # half-built: a machine with no zip tool is told what to install.
      class Archive

        REDIRECTS = 5
        MEMBERS = %w[data.noun data.verb data.adj data.adv index.sense].freeze

        # @param [String] url Where the release is published.
        # @param [String] sha256 The digest the release must have, as hexadecimal.
        def initialize(url:, sha256:)
          @url = url
          @sha256 = sha256
        end

        # Fetches the release into the path given, following redirects.
        def download(path)
          uri = URI.parse(@url)
          REDIRECTS.times do
            redirect = request(uri, path)
            return path if redirect.nil?

            uri = redirect
          end
          abort "words-data-oewn: #{@url} redirected more than #{REDIRECTS} times"
        end

        # Checks a file against the digest this archive is known by.
        def verify(path)
          found = Digest::SHA256.file(path).hexdigest
          return if found == @sha256

          abort "words-data-oewn: #{path} has the SHA-256 #{found}, and the edition this version " \
                "carries has #{@sha256}. Nothing was unpacked from it."
        end

        # Unpacks the edition's data files into the directory the gem ships, leaving whatever else
        # the archive holds behind.
        def unpack(path, out)
          FileUtils.rm_rf(out)
          scratch = File.join(out, ".extract")
          unzip(path, scratch)
          copy(inside(scratch), out)
          FileUtils.rm_rf(scratch)
          check(out)
        end

        private

        def request(uri, path)
          redirect = nil
          Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
            http.request(Net::HTTP::Get.new(uri.request_uri)) { |response| redirect = answer(response, uri, path) }
          end
          redirect
        end

        def answer(response, uri, path)
          case response
          when Net::HTTPSuccess then write(response, path)
          when Net::HTTPRedirection then URI.join(uri.to_s, response["location"])
          else abort "words-data-oewn: #{uri} answered #{response.code} #{response.message}"
          end
        end

        def write(response, path)
          File.open(path, "wb") { |file| response.read_body { |chunk| file.write(chunk) } }
          nil
        end

        # Unpacks the archive with whichever of the two tools a machine has. Ruby's standard library
        # reads tar and gzip but not zip, so a build asks the tools already there; a machine with
        # neither is told what to install, and a file neither can read is refused as that rather than
        # being blamed on the machine.
        def unzip(path, into)
          FileUtils.mkdir_p(into)
          results = [attempt("unzip", "-q", "-o", path, "-d", into),
                     attempt("bsdtar", "-xf", path, "-C", into)]
          return if results.include?(true)

          abort(no_tool) if results.all?(&:nil?)
          abort "words-data-oewn: #{path} could not be unpacked, so it is not the archive this " \
                "build expects."
        end

        # What running a tool gave: true when it worked, false when it ran and failed, nil when it
        # could not be run at all.
        def attempt(command, *arguments)
          system(command, *arguments, out: File::NULL, err: File::NULL)
        rescue SystemCallError
          nil
        end

        def no_tool
          "words-data-oewn: this machine has neither `unzip` nor `bsdtar`, so the edition cannot be " \
            "unpacked. Install one, or unpack the archive yourself and name it with --oewn."
        end

        def inside(scratch)
          name = Dir.children(scratch).find { |child| child !~ /\A\./ }
          directory = File.join(scratch, name.to_s)
          File.directory?(directory) ? directory : scratch
        end

        def copy(from, out)
          FileUtils.mkdir_p(out)
          FileUtils.cp_r(Dir.glob(File.join(from, "*")), out)
        end

        def check(out)
          missing = MEMBERS.reject { |name| File.exist?(File.join(out, name)) }
          return if missing.empty?

          abort "words-data-oewn: the unpack holds no #{missing.join(', ')}, so it is not the edition."
        end

      end

    end
  end
end
