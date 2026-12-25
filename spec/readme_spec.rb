# frozen_string_literal: true

require "open3"
require "shellwords"

# The README prints what this gem answers: a command in one block, the output it gives in the next.
# Both are claims, so the output here is what the command prints now, compared with what the README
# shows. A README that shows an answer the library has stopped giving fails before it is published.
RSpec.describe "the output the README prints", :slow do
  let(:readme) { File.expand_path("../README.md", __dir__) }
  let(:page) { File.expand_path("../docs/usage.md", __dir__) }
  let(:lib) { File.expand_path("../lib", __dir__) }

  # A block of a page, as the language it is written in and what it holds.
  def block_pattern
    /^```(\w+)\n(.*?)^```$/m
  end

  # Each command the README shows with the output printed under it, as a pair, in the order the
  # README gives them. A command with no output under it is an instruction rather than a claim, and
  # the quick start job in CI runs those.
  def claims(file = readme)
    blocks = File.read(file).scan(block_pattern)
    blocks.each_with_index.filter_map do |(language, body), index|
      following = blocks[index + 1]
      [body, following[1]] if language == "sh" && following && following[0] == "text"
    end
  end

  # A command as the README writes it, with this checkout's library on the load path rather than an
  # installed copy: `ruby -rwords` finds it because lib/ is searched first.
  def run_command(command)
    words = Shellwords.split(command)
    raise "the README shows an answer under something else: #{command}" unless words.first == "ruby"

    Open3.capture3(RbConfig.ruby, "-I", lib, *words.drop(1))
  end

  it "prints, for every command it shows an answer under, that answer" do
    expect(claims.length).to be >= 5

    claims.each do |command, expected|
      output, errors, status = run_command(command)

      expect(status).to be_success, "#{command} failed: #{errors}"
      expect(output).to eq(expected), "the README shows another answer for: #{command}"
    end
  end

  # The detail the README moves to a page under docs/ is checked the same way: an answer there is a
  # claim about what the library gives, and one it has stopped giving is just as wrong.
  it "prints, for a page it links, every answer under a command as well" do
    expect(claims(page).length).to be >= 5

    claims(page).each do |command, expected|
      output, errors, status = run_command(command)

      expect(status).to be_success, "#{command} failed: #{errors}"
      expect(output).to eq(expected), "the page shows another answer for: #{command}"
    end
  end
end
