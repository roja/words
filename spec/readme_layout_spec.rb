# frozen_string_literal: true

# The README opens with the logo and the badges and then the sections in the order a reader looks
# for them. The header is the one piece of raw HTML it carries, so a stray tag anywhere else is a
# fault rather than a style choice, and every relative link has to name a file that is there.
RSpec.describe "the shape of the README" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:lines) { File.read(File.join(root, "README.md")).lines }
  let(:readme) { lines.join }
  let(:sections) { lines.filter_map { |line| line[/^## (.+)$/, 1] } }

  # The header, as the lines it is made of: the picture block, then the badges block.
  let(:header) { lines.take(12).join }

  it "opens with the picture and the badges, and nothing above them" do
    expect(lines.first).to eq "<p align=\"center\">\n"
    expect(header).to include "<picture>"
    expect(header).to include "docs/assets/logo-dark.svg"
    expect(header).to include "docs/assets/logo.svg"
    expect(header).to include "alt=\"words\""
    expect(header.scan(%r{<img src="https://img\.shields\.io|badge\.svg}).length).to eq 3
  end

  it "names both logo files where the header says they are" do
    expect(File).to exist(File.join(root, "docs/assets/logo.svg"))
    expect(File).to exist(File.join(root, "docs/assets/logo-dark.svg"))
  end

  it "has a heading for every section it carries and no top-level title" do
    expect(lines.grep(/^# /)).to be_empty
    expect(sections).to eq ["Status", "Quick start", "Usage", "Working on it", "Licence"]
  end

  # The header is the only raw HTML: every line outside it is blank, a heading, a paragraph, a
  # list item, a quote, a table row or a fenced block.
  it "keeps its raw HTML in the header alone" do
    expect(header).to include "</p>"

    stray = lines.drop(12).grep(/<\w+[^>]*>/)
    expect(stray).to be_empty, "raw HTML outside the header: #{stray.inspect}"
  end

  it "stays within the length a reader will scroll" do
    expect(lines.length).to be < 150
  end

  # A relative link on the repository, the gem's page or an unpacked gem is dead unless the file it
  # names is there, and an anchor is not a file. A link to another site is somebody else's page.
  it "links by relative path only to files in the tree" do
    linked = readme.scan(/\]\(([^)\s]+)\)/).flatten
                   .reject { |target| target.match?(/\A(?:[a-z]+:|#)/) }
                   .map { |target| target.sub(/#.*\z/, "") }
                   .reject(&:empty?)

    expect(linked).not_to be_empty
    linked.each do |target|
      expect(File).to exist(File.join(root, target)), "the README links #{target}, which is not in the tree"
    end
  end
end
