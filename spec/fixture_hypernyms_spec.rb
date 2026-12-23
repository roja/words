# frozen_string_literal: true

# A hypernym walk climbs from a sense to the root of its tree, and each step is a pointer the data
# file writes. The extract holds the senses of a few words and the synsets their relations name, so
# a walk from one of them climbs into the space the extract leaves out unless every `@` and `@i`
# pointer lands on a synset it holds at the offset its id names. This reads every data line the
# extract holds and follows each of those pointers, so a line taken out of it is a dangling pointer
# named here rather than a walk that reads padding.
RSpec.describe "the hypernym pointers of the fixture dictionary" do
  # The extract laid out at the offsets its synsets name, which is where a pointer reads.
  let(:fixture) { PaddedDictionary.for_fixture }

  # The data file each part of speech letter names, as a pointer writes the letter.
  def data_file_of(pos)
    { "n" => "noun", "v" => "verb", "a" => "adj", "s" => "adj", "r" => "adv" }.fetch(pos)
  end

  # The pointer types whose destination is a hypernym: the plain one and the one an instance names.
  def hypernym_pointer?(symbol)
    %w[@ @i].include?(symbol)
  end

  # The synsets one data file of the laid out extract holds, as the fields of their lines, by the
  # offset each sits at.
  def synsets_in(part)
    @synsets_in ||= {}
    @synsets_in[part] ||= held_in(part)
  end

  # The synsets one data file of the extract holds, read from the file laid out at their offsets: a
  # synset is held where the line is the one whose id is the offset it begins at, and the space of
  # the synsets the extract leaves out is read as the blanks before a line.
  def held_in(part)
    path = File.join(fixture, "data.#{part}")
    return {} unless File.exist?(path)

    held = {}
    File.open(path, "rb") do |file|
      file.each_line { |line| hold_entry(file, line, held) }
    end
    held
  end

  # One line of a data file, held under the offset its id names where that is the offset it sits at.
  def hold_entry(file, line, held)
    entry = line.lstrip
    offset = entry[/\A(\d{8}) /, 1]
    return if offset.nil?

    start = file.pos - line.bytesize + (line.bytesize - entry.bytesize)
    held[offset] = entry.split(" ") if start == offset.to_i
  end

  # The pointers of one entry, as its line writes them: a symbol, the offset of the synset it names,
  # the letter of that synset's part of speech, and the word of each sense it holds between. A word
  # count is written in hexadecimal and a pointer count in base ten, as the file format writes them.
  def pointers_of(fields)
    counted = 4 + (Integer(fields[3], 16) * 2)
    Array.new(fields[counted].to_i) { |index| fields[counted + 1 + (index * 4), 4] }
  end

  # The pointers of every synset the extract holds that name one it does not hold, each written as
  # the synset the pointer is on, the pointer, and the synset the pointer names.
  def dangling_pointers
    %w[noun verb adj adv].flat_map do |part|
      synsets_in(part).each_value.flat_map do |fields|
        pointers_of(fields).filter_map do |symbol, offset, pos, _source|
          next unless hypernym_pointer?(symbol)
          next if synsets_in(data_file_of(pos)).key?(offset)

          "#{fields[2]}#{fields[0]} #{symbol} #{pos}#{offset}"
        end
      end
    end
  end

  it "lands every hypernym and instance hypernym pointer on a synset the extract holds" do
    dangling = dangling_pointers

    expect(dangling).to be_empty, "pointers that name no synset the extract holds: #{dangling.join(', ')}"
  end
end
