# frozen_string_literal: true

require "net/http"
require "uri"

module Words
  module Data

    # Fetches a dictionary's archive from the address its release records.
    #
    # A download is written to a file of its own, created exclusively, so a name that is already
    # there (a link another program planted, among others) is refused rather than written through.
    # A reply that is not a success, is longer than a dictionary can be, or redirects too often is
    # refused too. What the network says it cannot do becomes the gem's own complaint, with what to
    # do about it, rather than a socket error out of the middle of a download.
    module Fetch

      # The largest archive this version will read, so a reply from the network that is not a
      # dictionary is refused before it is written.
      MAXIMUM_BYTES = 64 * 1024 * 1024
      # How many redirects a download follows before it gives up.
      REDIRECTS = 5
      # What a fetch fails with when the network, or the name it was asked for, does not answer.
      NETWORK_FAILURES = [
        SocketError, OpenSSL::SSL::SSLError, Net::OpenTimeout, Net::ReadTimeout, Net::HTTPBadResponse,
        Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, Errno::ENETUNREACH,
        Errno::ETIMEDOUT, Errno::EPIPE
      ].freeze

      class << self

        # Fetches the release's archive to the file named, following its redirects.
        #
        # @param [Release] release The dictionary to fetch.
        # @param [String] path Where to write the archive, which must not exist yet.
        # @return [String] The path fetched to.
        # @raise [BadWordnetDataset] If the reply is not the archive, redirects too often, or the
        #   network does not answer.
        def to(release, path)
          uri = URI.parse(release.url)

          (REDIRECTS + 1).times do
            redirect = fetch(uri, path)
            return path if redirect.nil?

            uri = redirect
          end

          raise BadWordnetDataset, "the download of #{release.name} redirected more than #{REDIRECTS} " \
                                   "times: #{release.url}"
        end

        private

        # Fetches one address into a file: nil when the body was written there, or the address a
        # redirect points at.
        def fetch(uri, path)
          redirect = nil
          proxy = proxy_for(uri)
          Net::HTTP.start(uri.host, uri.port, *proxy, use_ssl: uri.scheme == "https") do |http|
            http.request(Net::HTTP::Get.new(uri.request_uri)) do |response|
              redirect = answer(response, uri, path)
            end
          end
          redirect
        rescue *NETWORK_FAILURES => e
          raise BadWordnetDataset, network_message(uri: uri, error: e)
        end

        def answer(response, uri, path)
          case response
          when Net::HTTPSuccess then write_body(response, path, uri)
          when Net::HTTPRedirection then redirected_to(uri, response)
          else
            raise BadWordnetDataset, "#{uri} answered #{response.code} #{response.message}, so there " \
                                     "is no archive to unpack."
          end
        end

        # The address a redirect points at. A redirect from an address read over TLS to one that
        # would not be is refused rather than followed: a dictionary is read once and trusted, so
        # the connection it arrives over is the one that was asked for.
        def redirected_to(uri, response)
          destination = URI.join(uri.to_s, response["location"])

          return destination unless uri.scheme == "https" && destination.scheme != "https"

          raise BadWordnetDataset, "#{uri} redirects to #{destination}, which is not served over " \
                                   "TLS. A download that would stop being verified is refused rather " \
                                   "than followed: fetch the dictionary from an address served over " \
                                   "https, or install it by hand and name its directory."
        end

        # Writes the body of a reply to a file of its own, created exclusively: a file that is
        # already there is refused rather than written through, which is what stops a link planted
        # at the name from being followed.
        def write_body(response, path, uri)
          size = 0
          File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::BINARY, 0o600) do |file|
            response.read_body do |chunk|
              size += chunk.bytesize
              raise BadWordnetDataset, "#{uri} answered more than #{MAXIMUM_BYTES} bytes" if size > MAXIMUM_BYTES

              file.write(chunk)
            end
          end
          nil
        end

        # The proxy this machine reaches the network through, as the four arguments the connection
        # takes, or four nils when it names none.
        #
        # Ruby's own lookup is used, so the variables are the ones it reads for an address: the one for
        # the address's own scheme, spelled either way, then the one that names a proxy for every
        # scheme, and `no_proxy`, which names the hosts a machine reaches directly, is honoured rather
        # than ignored. The connection's own lookup reads the environment as an `http` address whatever
        # it connects to, which is why a TLS address read only `http_proxy` before this: that variable
        # is still read, after the address's own, so a machine that reached the network through it
        # alone goes on doing so.
        #
        # @param [URI] uri The address about to be read.
        # @return [Array(String, Integer, String, String), Array(nil, nil, nil, nil)] The proxy.
        def proxy_for(uri)
          proxy = uri.find_proxy || as_http(uri).find_proxy
          return [nil, nil, nil, nil] if proxy.nil?

          # A value with no scheme is read as a scheme-relative reference, which is what a bare
          # `host:port` means here: the connection decides how to reach it.
          proxy = URI.parse("//#{proxy}") if proxy.host.nil?
          [proxy.host, proxy.port, proxy.user, proxy.password]
        rescue URI::Error
          [nil, nil, nil, nil]
        end

        # The same address as one served over plain HTTP, which is how the connection's own lookup
        # reads the environment whatever scheme it connects to, and which is where `http_proxy` is
        # read from for a TLS address.
        #
        # @param [URI] uri The address about to be read.
        # @return [URI::HTTP] The address, as one served over plain HTTP.
        def as_http(uri)
          parts = { host: uri.host, path: "/" }
          parts[:port] = uri.port if uri.port
          URI::HTTP.build(parts)
        end

        # What to do when the network does not answer, rather than only that it did not.
        def network_message(uri:, error:)
          "could not fetch #{uri}: #{error.message} (#{error.class}). Check the network and any " \
            "proxy this machine needs, https_proxy or HTTPS_PROXY for an address served over TLS, " \
            "or install an archive you already have with " \
            "Words::Data.install(\"princeton-3.0\", \"path/to/WordNet-3.0.tar.gz\")."
        end

      end

    end

  end
end
