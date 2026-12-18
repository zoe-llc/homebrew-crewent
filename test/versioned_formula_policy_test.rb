# frozen_string_literal: true

require "minitest/autorun"
require "digest"
require "json"
require "pathname"
require_relative "../scripts/verify_formula_activation_policy"

class VersionedFormulaPolicyTest < Minitest::Test
  VERSION = "0.2.27"
  ARTIFACT_SHA256 = "79ba5968ea7ed16281691937f74cd6b14b1bea5fac9b42c55a740630bd8b8773"
  BOTTLE_DIGESTS = {
    "arm64_sequoia" => "6bd9fd4d9b8948e5a23eb75e058609e29978bd85ab0622f6a6176c14b0128145",
    "arm64_linux" => "638466eb6cf761edfc14d7b416d5af919e8bb132ad3cb4f0e52794c88503dde8",
    "x86_64_linux" => "62caaea9b666080fbaa375791b9dcc86df5f182d5f7fcd5ada6bd67f3c9f58d0"
  }.freeze
  TAG_TO_TARGET = {
    "arm64_sequoia" => "macos-arm64",
    "arm64_linux" => "linux-arm64",
    "x86_64_linux" => "linux-x86_64"
  }.freeze

  def test_activated_versioned_formula_requires_versioned_bottle_evidence
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      write_versioned_formula(root)

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/versioned-bottle/, error.message)
    end
  end

  def test_versioned_formula_enforces_class_keg_only_and_source_guard
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      write_versioned_formula(
        root,
        class_name: "Crewent",
        keg_only: false,
        include_source_guard: false
      )
      write_versioned_evidence(root, formula_sha256: "0" * 64)

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/versioned Formula class/, error.message)
    end
  end

  def test_versioned_filename_must_match_url_version
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      write_versioned_formula(root, url_version: "0.2.28")

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/filename version/, error.message)
    end
  end

  def test_versioned_evidence_binds_formula_artifact_and_three_bottle_digests
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      formula_path = write_versioned_formula(root)
      formula_sha256 = Digest::SHA256.file(formula_path).hexdigest
      write_versioned_evidence(root, formula_sha256: formula_sha256)

      PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
    end
  end

  def test_versioned_evidence_requires_three_anonymous_canary_pass_receipts
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      formula_path = write_versioned_formula(root)
      formula_sha256 = Digest::SHA256.file(formula_path).hexdigest
      write_versioned_evidence(root, formula_sha256: formula_sha256, canary_count: 2)

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/exactly three/, error.message)
    end
  end

  def test_rejects_orphan_versioned_bottle_evidence
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      root.join("docs", "verification").mkpath
      root.join("docs", "verification", "versioned-bottle-#{VERSION}.json").write("{}")

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/no matching Formula/, error.message)
    end
  end

  def test_rejects_disabled_exact_versioned_formula
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      path = root.join("Formula", "crewent@#{VERSION}.rb")
      root.join("Formula").mkpath
      path.write(<<~RUBY)
        # frozen_string_literal: true
        class CrewentAT0227 < Formula
          disable! date: "2026-12-18", because: "has no activated internal #{VERSION} distribution"
        end
      RUBY

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/must not declare disable!/, error.message)
    end
  end

  def test_versioned_formula_rejects_a_different_bottle_root_url
    Dir.mktmpdir do |tmpdir|
      root = Pathname(tmpdir)
      write_versioned_formula(
        root,
        bottle_root: %(root_url "https://ghcr.io/v2/zoe-llc/crewent/crewent/#{VERSION}")
      )

      error = assert_raises(PublicTap::FormulaActivationPolicyError) do
        PublicTap::FormulaActivationPolicy.verify_versioned_formulas!(root: root)
      end
      assert_match(/must declare the exact HTTPS bottle root_url/, error.message)
    end
  end

  private

  def write_versioned_formula(
    root,
    class_name: "CrewentAT0227",
    keg_only: true,
    include_source_guard: true,
    url_version: VERSION,
    bottle_root: 'root_url "https://crewent-homebrew-bottles.kaz-083.workers.dev"'
  )
    root.join("Formula").mkpath
    path = root.join("Formula", "crewent@#{VERSION}.rb")
    keg_line = keg_only ? "  keg_only :versioned_formula\n" : ""
    guard = if include_source_guard
              <<~RUBY
                    if ENV["HOMEBREW_CLI_DISTRIBUTION_BOTTLE_BUILD"] != "1"
                      odie "Prebuilt bottle required; consumer source fallback is disabled"
                    end
              RUBY
            else
              ""
            end
    path.write(<<~RUBY)
      # frozen_string_literal: true
      class #{class_name} < Formula
        desc "Internal CLI distribution"
        homepage "https://github.com/zoe-llc/crewent"
      #{keg_line}  url "https://github.com/zoe-llc/crewent/releases/download/cli-v#{url_version}/crewent-cli-#{url_version}.tgz"
        sha256 "#{ARTIFACT_SHA256}"
        bottle do
          #{bottle_root}
          sha256 cellar: :any_skip_relocation, arm64_sequoia: "#{BOTTLE_DIGESTS.fetch("arm64_sequoia")}"
          sha256 cellar: :any_skip_relocation, arm64_linux:   "#{BOTTLE_DIGESTS.fetch("arm64_linux")}"
          sha256 cellar: :any_skip_relocation, x86_64_linux:  "#{BOTTLE_DIGESTS.fetch("x86_64_linux")}"
        end
        def install
      #{guard}      end
        test { }
      end
    RUBY
    path
  end

  def write_versioned_evidence(root, formula_sha256:, canary_count: 3)
    root.join("docs", "verification").mkpath
    candidate_head_sha = "a" * 40
    source_sha = "b" * 40
    authorization_sha = "c" * 40
    evidence = {
      "schema" => "crewent.homebrew-versioned-bottle/v1",
      "version" => VERSION,
      "artifactSha256" => ARTIFACT_SHA256,
      "formulaSha256" => formula_sha256,
      "sourceSha" => source_sha,
      "authorizationSha" => authorization_sha,
      "manifestSha256" => "d" * 64,
      "candidateHeadSha" => candidate_head_sha,
      "tapRepository" => "zoe-llc/homebrew-crewent",
      "qualifiedFormula" => "zoe-llc/crewent/crewent@#{VERSION}",
      "bottleRoot" => "https://crewent-homebrew-bottles.kaz-083.workers.dev",
      "bottles" => BOTTLE_DIGESTS.map do |tag, digest|
        {
          "schema" => "crewent.homebrew-versioned-bottle-digest/v1",
          "tag" => tag,
          "target" => TAG_TO_TARGET.fetch(tag),
          "sha256" => digest,
          "blobUrl" => "https://crewent-homebrew-bottles.kaz-083.workers.dev/crewent%40#{VERSION}-#{VERSION}.#{tag}.bottle.tar.gz",
          "status" => "PASS"
        }
      end,
      "canaries" => %w[linux-arm64 linux-x86_64 macos-arm64].take(canary_count).map do |target|
        {
          "schema" => "crewent.homebrew-versioned-canary-receipt/v1",
          "target" => target,
          "status" => "PASS",
          "candidateHeadSha" => candidate_head_sha,
          "formulaSha256" => formula_sha256,
          "sourceSha" => source_sha
        }
      end
    }
    root.join("docs", "verification", "versioned-bottle-#{VERSION}.json").write(JSON.generate(evidence))
  end
end