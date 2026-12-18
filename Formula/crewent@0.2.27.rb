# frozen_string_literal: true

require "json"
require "shellwords"

# Internal CLI distribution Formula.
class CrewentAT0227 < Formula
  desc "Internal CLI distribution"
  homepage "https://github.com/zoe-llc/crewent"

  bottle do
    root_url "https://ghcr.io/v2/zoe-llc/crewent"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "beb23de6e7260fa52e782fca3e403917c87f7f4133b7919cb71e66e2234c3623"
    sha256 cellar: :any_skip_relocation, arm64_linux:   "f4ddd491494db6010cbf8bfdead52c2088f4c103214eb06e4f23cfebc9e8c6ba"
    sha256 cellar: :any_skip_relocation, x86_64_linux:  "25be82aca8e034436a57a53d8c7702344d85bfa237d0d46ca99857b4a34e629c"
  end
  keg_only :versioned_formula

  url "https://github.com/zoe-llc/crewent/releases/download/cli-v0.2.27/crewent-cli-0.2.27.tgz"
  sha256 "79ba5968ea7ed16281691937f74cd6b14b1bea5fac9b42c55a740630bd8b8773"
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
