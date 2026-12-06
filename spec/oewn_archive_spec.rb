# frozen_string_literal: true

require "digest"
require "fileutils"
require "stringio"

require_relative "../words-data-oewn/lib/words/data/oewn/archive"

# What the data gem's build will and will not accept from the network.
#
# The edition is fetched and unpacked, so the digest is the only thing standing between a user and a
# dictionary that is not the one this gem says it carries. These examples feed it both.
RSpec.describe Words::Data::Oewn::Archive do
  after { Array(@temporary).each { |directory| FileUtils.remove_entry(directory) } }

  let(:body) { "the edition, which stands in for an archive here" }
  let(:digest) { Digest::SHA256.hexdigest(body) }
  let(:archive) { described_class.new(url: "the release this build records", sha256: digest) }

  def file(body_written)
    Dir.mktmpdir("words-archive").tap do |directory|
      (@temporary ||= []) << directory
      File.write(File.join(directory, "archive.zip"), body_written)
    end
  end

  # What the build said before it stopped. The build refuses by aborting, so its complaint is the
  # whole of the answer a user sees, and the process leaving is part of the behaviour.
  def refusal
    original = $stderr
    $stderr = StringIO.new
    yield
    "nothing was refused"
  rescue SystemExit
    $stderr.string
  ensure
    $stderr = original
  end

  describe "the digest the edition is known by" do
    it "takes a file whose digest is the one recorded" do
      expect { archive.verify(File.join(file(body), "archive.zip")) }.not_to raise_error
    end

    it "refuses a file whose digest is another, and says what both are" do
      message = refusal { archive.verify(File.join(file("another edition entirely"), "archive.zip")) }

      expect(message).to include("has the SHA-256 #{Digest::SHA256.hexdigest('another edition entirely')}")
      expect(message).to include("Nothing was unpacked from it")
    end
  end

  describe "unpacking what it was given" do
    # A file that is not an archive at all is refused as that, rather than being reported as a machine
    # with no zip tool: the two are different problems and only one of them is the user's to fix.
    it "refuses a file it cannot unpack, and does not blame the machine for it" do
      path = File.join(file(body), "archive.zip")
      message = refusal { archive.unpack(path, File.join(@temporary.last, "data")) }

      expect(message).to include("could not be unpacked")
      expect(message).not_to include("neither")
    end
  end
end
