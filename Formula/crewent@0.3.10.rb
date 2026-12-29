# frozen_string_literal: true

require "json"
require "shellwords"

# Internal CLI distribution Formula.
class CrewentAT0310 < Formula
  desc "Internal CLI distribution"
  homepage "https://github.com/zoe-llc/crewent"

  bottle do
    root_url "https://crewent-homebrew-bottles.kaz-083.workers.dev"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "18ba3479d959fd51b67fdad1c9b0eb4ed3c72f6cc71a657f30768bc8b23c1a12"
    sha256 cellar: :any_skip_relocation, arm64_linux:   "e0160c41de7c369d9599e1f17c6e7a36f7fd01bcd8f89e13722ecdf6d3af236e"
    sha256 cellar: :any_skip_relocation, x86_64_linux:  "fa29d04b80fdadad3cef3fd30d3778343a44e8fb24b10c268b9c0779839683f7"
  end
  keg_only :versioned_formula

  url "https://github.com/zoe-llc/crewent/releases/download/cli-v0.3.10/crewent-cli-0.3.10.tgz"
  sha256 "776f26d9da392c872d094630c9a008fc454a1abdc7dbe35a92c700d6c36385f1"
  license :cannot_represent

  depends_on "node@22"

  def install
    if ENV["HOMEBREW_CLI_DISTRIBUTION_BOTTLE_BUILD"] != "1"
      odie "Prebuilt bottle required; consumer source fallback is disabled"
    end

    package_root = buildpath
    odie "npm package metadata is missing" unless (package_root/"package.json").file?
    libexec.install package_root.children

    metadata = JSON.parse((libexec/"package.json").read)
    bin_map = metadata.fetch("bin")
    expected_commands = ["crewent"]
    if bin_map.keys.sort != expected_commands.sort
      odie "package command set does not match the release manifest"
    end

    expected_commands.each do |command|
      relative = bin_map.fetch(command)
      odie "package command path is unsafe" unless relative.is_a?(String)

      parts = relative.delete_prefix("./").split("/")
      safe_parts = parts.any? && parts.none? do |part|
        part.empty? || part == "." || part == ".." || !part.match?(/\A[A-Za-z0-9_.-]+\z/)
      end
      odie "package command path is unsafe" unless safe_parts
      entry = libexec.join(*parts).cleanpath
      odie "package command escapes libexec" unless entry.to_s.start_with?("#{libexec}/")
      write_launcher bin/command, entry
    end

    command_aliases = ["crw"]
    command_aliases.each do |command_alias|
      odie "package command alias conflicts with a package command" if bin_map.key?(command_alias)
      relative = bin_map.fetch("crewent")
      entry = libexec.join(*relative.delete_prefix("./").split("/")).cleanpath
      write_launcher bin/command_alias, entry
    end
  end

  def write_launcher(launcher, entry)
    node = formula_opt_bin("node@22")/"node"
    launcher.dirname.mkpath
    launcher.write "#!/bin/bash\nexec #{node.to_s.shellescape} #{entry.to_s.shellescape} " + '"$@"' + "\n"
    launcher.chmod 0555
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/crewent --version")
    assert_match(/(^|[[:space:]])-h, --help([[:space:]]|$)/, shell_output("#{bin}/crewent --help"))
    assert_match version.to_s, shell_output("#{bin}/crw --version")
  end
end
