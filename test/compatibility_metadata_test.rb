# frozen_string_literal: true

require "minitest/autorun"

class CompatibilityMetadataTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_formula_surface_has_no_compatibility_metadata
    refute File.exist?(File.join(ROOT, "formula_renames.json"))
    Dir.glob(File.join(ROOT, "Formula", "*.rb")).sort.each do |path|
      base = File.basename(path)
      allowed = base == "crewent.rb" || base.match?(/\Acrewent@(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.rb\z/)
      assert allowed, "unexpected Formula surface file #{base}"
    end
    assert File.exist?(File.join(ROOT, "Formula", "crewent.rb"))
  end
end
