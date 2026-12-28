# frozen_string_literal: true

require "json"
require "shellwords"

# Internal CLI distribution Formula.
class CrewentAT0311 < Formula
  desc "Internal CLI distribution"
  homepage "https://github.com/zoe-llc/crewent"

  bottle do
    root_url "https://crewent-homebrew-bottles.kaz-083.workers.dev"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "5183fdc2e3fdd322e365de5ff12d59f879e1ae8515794dd85a19697f1cf69b28"
    sha256 cellar: :any_skip_relocation, arm64_linux:   "bcc1622ca5344f604b504122a6970d92a3af9e1c660f893d265221ec7dd8e8dc"
    sha256 cellar: :any_skip_relocation, x86_64_linux:  "ec4c0edc710108dd760c814673937ae024206aecb457bf9a3a0efff91e4bf325"
  end
  keg_only :versioned_formula

  url "https://github.com/zoe-llc/crewent/releases/download/cli-v0.3.11/crewent-cli-0.3.11.tgz"
  sha256 "02dc1b55f322e32ff0e4a2c3891171d3f1c41982a595507e152823ac3ab2cf04"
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
