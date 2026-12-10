# frozen_string_literal: true

require "open3"
require "tmpdir"
require "fileutils"
require "rbconfig"

# `words-wordnet` was the second name `words` was published under in 2012, with one version and a
# few thousand downloads, and an install note from that year can still name it. It answers again as
# a gem that carries no code and only installs `words`, so a program that asks for it by the old
# name gets the library rather than a name nobody maintains.
#
# The gem is built and installed here rather than read from the tree, since the fault this guards
# is a shim that builds and does not resolve: a gem whose `require` file is missing, or that names a
# version of `words` no release answers, installs cleanly and fails only when a program asks for it.
RSpec.describe "the words-wordnet compatibility gem", :slow do
  let(:root) { File.expand_path("..", __dir__) }
  let(:shim_directory) { File.join(root, "compat", "words-wordnet") }
  let(:shim_gemspec_path) { File.join(shim_directory, "words-wordnet.gemspec") }
  let(:specification) { Gem::Specification.load(shim_gemspec_path) }

  it "declares one runtime dependency, so installing it installs the library" do
    dependencies = specification.runtime_dependencies.map do |dependency|
      [dependency.name, dependency.requirement.to_s]
    end

    expect(dependencies).to eq [["words", "~> 1.0"]]
  end

  # The message is the whole of what a reader sees at install time, so it has to say what happened
  # to the name they typed rather than only that the gem is deprecated.
  it "tells the reader at install time what the name became" do
    expect(specification.post_install_message).to match(/depend on `?words`? directly/)
  end

  it "installs beside words and answers Words::Wordnet when it is required by its old name" do
    Dir.mktmpdir("words-wordnet") do |directory|
      gem_home = File.join(directory, "gems")
      FileUtils.mkdir_p(gem_home)
      words_gem = build(File.join(root, "words.gemspec"), directory)
      shim_gem = build(shim_gemspec_path, directory)

      install(gem_home, words_gem)
      install(gem_home, shim_gem)
      output = require_it(gem_home)

      expect(output).to eq "Words::Wordnet"
    end
  end

  # `gem build` reads the file list against the directory it is run from and writes its output into
  # it, so each gem is built from its own directory and given an output path elsewhere.
  def build(gemspec, output_directory)
    name = File.basename(gemspec, ".gemspec")
    output = File.join(output_directory, "#{name}.gem")
    command = ["gem", "build", File.basename(gemspec), "--output", output]
    environment = { "SOURCE_DATE_EPOCH" => epoch }
    _, errors, status = Open3.capture3(environment, *command, chdir: File.dirname(gemspec))

    expect(status).to be_success, errors
    output
  end

  # The epoch is fixed so that a build made here and a build made on a release day carry the same
  # bytes: it is the commit the gemspec was last changed in, not the clock.
  def epoch
    _, output, status = Open3.capture3("git", "log", "-1", "--format=%ct", "--", "compat/words-wordnet", chdir: root)

    status.success? && !output.strip.empty? ? output.strip : "1765017600"
  end

  # A scratch gem home of its own, with the bundler's environment dropped: the gems being installed
  # are not in this project's Gemfile, and the resolver has to see only what has been put here.
  def install(gem_home, path)
    environment = { "GEM_HOME" => gem_home, "GEM_PATH" => gem_home, "RUBYOPT" => nil, "BUNDLE_GEMFILE" => nil }
    _, errors, status = Bundler.with_unbundled_env do
      Open3.capture3(environment, "gem", "install", "--local", "--no-document", path)
    end

    expect(status).to be_success, errors
  end

  # A process of its own, with nothing but these two gems on its path: the library is asked for by
  # the old name and has to answer from the gem installed under the new one.
  def require_it(gem_home)
    environment = { "GEM_HOME" => gem_home, "GEM_PATH" => gem_home, "RUBYOPT" => nil, "BUNDLE_GEMFILE" => nil }
    output, errors, status = Bundler.with_unbundled_env do
      Open3.capture3(environment, RbConfig.ruby, "-e", 'require "words-wordnet"; print Words::Wordnet.name')
    end

    expect(status).to be_success, errors
    output
  end
end
