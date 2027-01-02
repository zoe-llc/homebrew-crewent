# frozen_string_literal: true

require "json"
require "shellwords"

# Internal CLI distribution Formula.
class CrewentAT0315 < Formula
  desc "Internal CLI distribution"
  homepage "https://github.com/zoe-llc/crewent"

  bottle do
    root_url "https://crewent-homebrew-bottles.kaz-083.workers.dev"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "1927a63e765e06d7daf8e2fc67c2ebdd8f270cb22c9e1f05c22f7c5409bc8bcd"
    sha256 cellar: :any_skip_relocation, arm64_linux:   "9c5330e683d90dc5f474f827cdfa29ed13f0d80dc57a98596301e174c2800934"
    sha256 cellar: :any_skip_relocation, x86_64_linux:  "ed82fae46ded78d06ad2c06cb27b93c1b49dd6ef30219be58c6cef18b750b561"
  end
  keg_only :versioned_formula

  url "https://github.com/zoe-llc/crewent/releases/download/cli-v0.3.15/crewent-cli-0.3.15.tgz"
  sha256 "1077d8283ecb1e94225561df294a05c6621b1fc5fa11afdf15d79fb082aa79fb"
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
