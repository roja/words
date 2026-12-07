# frozen_string_literal: true

# What opening a dictionary and looking a word up cost, against a real one. These are the numbers
# the README states, so they are measured here as well, with a margin wide enough that a busy
# machine passes and a return of the whole-file read of the sense index does not.
#
# Before version 1.0 read the sense index on first use, opening a dictionary read all seven
# megabytes of it and held about 110 MB: 2.1 s for the open on this machine, and 2.0 s for the
# next one in the same process. It is now 0.19 to 0.24 s the first time in a process and tens of ms
# after that, and two opens add about 2 to 3 MB, which is the figure the README and the changelog
# state.
RSpec.describe "the cost of a dictionary", :slow do
  let(:dataset) { RSpec.configuration.wordnet_dataset }

  # What an open is allowed, which is a tenth of the 2.1 s the read of the index took, so that a
  # slow machine passes and the read coming back is caught.
  let(:first_open_ms) { 1500 }
  let(:second_open_ms) { 750 }
  # A word the connection has answered already is read out of what it remembers: a hash read,
  # which is microseconds, so a repeat that costs an index read of 2 ms stands out.
  let(:repeat_lookup_ms) { 0.5 }
  # The first read of the sense index, which builds a table once for each dictionary and leaves a
  # copy of it: the README states about a second for the build and under 10 ms in every process
  # after it. This ceiling is wide, against the 2.1 s a read of the whole index cost at open.
  let(:first_index_read_ms) { 10_000 }
  # A fraction of the 110 MB an open used to hold, and many times what it holds now.
  let(:open_memory_mb) { 40 }
  # What two opens add to the memory of a process of their own, printed in megabytes. A second
  # process is what makes this a measurement: memory an earlier example freed is still held by this
  # one, and would hide what the opens took.
  let(:two_opens_script) do
    <<~'RUBY'
      def held
        File.read("/proc/self/status")[/VmRSS:\s+(\d+) kB/, 1].to_i / 1024.0
      end

      before = held
      one = Words::Wordnet.new(:pure, ENV.fetch("WORDS_WORDNET"))
      two = Words::Wordnet.new(:pure, ENV.fetch("WORDS_WORDNET"))
      print (held - before).round(1)
    RUBY
  end

  before do
    skip "no WordNet dictionary: set WORDS_WORDNET to a directory of data files" unless dataset
  end

  def now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # How long a block took, in milliseconds.
  def milliseconds
    from = now
    yield
    (now - from) * 1000
  end

  # The memory this process holds, in megabytes, where the system reports it.
  def resident_megabytes
    File.read("/proc/self/status")[/VmRSS:\s+(\d+) kB/, 1].to_i / 1024.0
  end

  def memory_of_two_opens
    command = [RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), "-rwords", "-e", two_opens_script]

    IO.popen(command, &:read).to_f
  end

  it "opens without reading the sense index, which is read the first time a sense is asked for" do
    words = nil
    also = nil
    first = milliseconds { words = Words::Wordnet.new(:pure, dataset) }
    second = milliseconds { also = Words::Wordnet.new(:pure, dataset) }

    expect(first).to be < first_open_ms
    expect(second).to be < second_open_ms

    # The index is read for the sense key of a synset, which is where the cost moved to.
    expect(words.find("mouse").nouns.first.sense_keys).to eq ["mouse%1:05:00::"]
  ensure
    words&.close!
    also&.close!
  end

  it "holds a couple of megabytes for an open, since the second shares the first's index" do
    skip "this machine does not report its memory" unless File.exist?("/proc/self/status")

    ENV["WORDS_WORDNET"] = dataset
    expect(memory_of_two_opens).to be < open_memory_mb
  end

  # The README states the first lookup of a word as 0.6 to 1.7 ms and the build of the sense index
  # as about a second once. Both are ceilings here, wide enough for a busy machine and narrow enough
  # to catch a read of the index at open, which took 2.1 s.
  it "answers a word it has not met, and reads the sense index once for all of them" do
    words = Words::Wordnet.new(:pure, dataset)
    words.find("mouse")

    expect(milliseconds { words.find("aardvark") }).to be < 100
    expect(milliseconds { words.find("mouse").nouns.first.frequency }).to be < first_index_read_ms
    expect(milliseconds { words.find("dog").nouns.first.sense_keys }).to be < 100
  ensure
    words&.close!
  end

  it "answers a word it has answered already out of what the connection remembers" do
    words = Words::Wordnet.new(:pure, dataset)
    words.find("mouse")

    expect(words.find("mouse").synset_ids).not_to be_empty
    expect(milliseconds { 100.times { words.find("mouse") } } / 100).to be < repeat_lookup_ms
  ensure
    words&.close!
  end
end
