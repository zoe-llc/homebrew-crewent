# frozen_string_literal: true

require "json"
require "shellwords"

# Internal CLI distribution Formula.
class CrewentAT031 < Formula
  desc "Internal CLI distribution"
  homepage "https://github.com/zoe-llc/crewent"

  bottle do
    root_url "https://crewent-homebrew-bottles.kaz-083.workers.dev"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "a1f06f9349003e05ebfa28b08d079d942836f34d53f2c88359c432beaf054b45"
    sha256 cellar: :any_skip_relocation, arm64_linux:   "6b8d9bfc044ef8a70a91733cf9fa630da8df70359b32c9769005cab7e8bfe46e"
    sha256 cellar: :any_skip_relocation, x86_64_linux:  "8ea789d064e77ee0ab220bf3aed374907982b037eec34b2693dd2b7d2c4745c2"
  end
  keg_only :versioned_formula

  url "https://github.com/zoe-llc/crewent/releases/download/cli-v0.3.1/crewent-cli-0.3.1.tgz"
  sha256 "ce37e52a5ba0a9b8d91820c86fb52a7a6d4351c21af5ae1e378a06cec60d6ba0"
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
