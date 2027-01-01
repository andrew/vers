# frozen_string_literal: true

require "test_helper"

class TestParser < Minitest::Test
  def setup
    @parser = Vers::Parser.new
  end

  def test_parse_vers_uri_basic
    range = @parser.parse("vers:npm/>=1.2.3|<2.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("2.0.0")
    refute range.contains?("1.0.0")
  end

  def test_parse_vers_uri_single_constraint
    range = @parser.parse("vers:gem/>=1.0.0")
    assert range.contains?("1.0.0")
    assert range.contains?("2.0.0")
    refute range.contains?("0.9.0")
  end

  def test_parse_vers_uri_exact_version
    range = @parser.parse("vers:pypi/1.2.3")
    assert range.contains?("1.2.3")
    refute range.contains?("1.2.4")
  end

  def test_parse_vers_uri_with_exclusion
    range = @parser.parse("vers:npm/>=1.0.0|!=1.5.0|<2.0.0")
    assert range.contains?("1.4.0")
    assert range.contains?("1.6.0")
    refute range.contains?("1.5.0")  # excluded
    refute range.contains?("2.0.0")
  end

  def test_parse_star_wildcard
    range = @parser.parse("*")
    assert range.unbounded?
    assert range.contains?("0.0.1")
    assert range.contains?("999.999.999")
  end

  def test_parse_invalid_vers_uri
    assert_raises(ArgumentError) do
      @parser.parse("invalid:format")
    end
    
    assert_raises(ArgumentError) do
      @parser.parse("not-a-vers-uri")
    end
  end

  def test_parse_native_npm_caret
    range = @parser.parse_native("^1.2.3", "npm")
    assert range.contains?("1.2.3")
    assert range.contains?("1.9.9")
    refute range.contains?("2.0.0")
    refute range.contains?("1.1.0")
  end

  def test_parse_native_npm_tilde
    range = @parser.parse_native("~1.2.3", "npm")
    assert range.contains?("1.2.3")
    assert range.contains?("1.2.9")
    refute range.contains?("1.3.0")
    refute range.contains?("1.1.0")
  end

  def test_parse_native_npm_hyphen_range
    range = @parser.parse_native("1.2.3 - 2.3.4", "npm")
    assert range.contains?("1.2.3")
    assert range.contains?("2.0.0")
    assert range.contains?("2.3.4")
    refute range.contains?("1.2.2")
    refute range.contains?("2.3.5")
  end

  def test_parse_native_npm_or_operator
    range = @parser.parse_native("^1.2.3 || ^2.0.0", "npm")
    assert range.contains?("1.5.0")  # matches ^1.2.3
    assert range.contains?("2.5.0")  # matches ^2.0.0
    refute range.contains?("1.1.0")  # matches neither
    refute range.contains?("3.0.0")  # matches neither
  end

  def test_parse_native_npm_and_constraints
    range = @parser.parse_native(">=1.2.3 <2.0.0", "npm")
    assert range.contains?("1.5.0")
    refute range.contains?("1.2.2")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_npm_wildcards
    tests = [
      ["*", true],
      ["x", true],
      ["X", true]
    ]
    
    tests.each do |input, should_be_unbounded|
      range = @parser.parse_native(input, "npm")
      assert_equal should_be_unbounded, range.unbounded?, "Failed for input: #{input}"
    end
  end

  def test_parse_native_gem_pessimistic
    range = @parser.parse_native("~> 1.2", "gem")
    assert range.contains?("1.2.0")
    assert range.contains?("1.9.9")
    refute range.contains?("2.0.0")
    refute range.contains?("1.1.9")
  end

  def test_parse_native_gem_pessimistic_patch
    range = @parser.parse_native("~> 1.2.3", "gem")
    assert range.contains?("1.2.3")
    assert range.contains?("1.2.9")
    refute range.contains?("1.3.0")
    refute range.contains?("1.2.2")
  end

  def test_parse_native_gem_comma_separated
    range = @parser.parse_native(">= 1.0, < 2.0", "gem")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_gem_pessimistic_with_comma_requirement
    range = @parser.parse_native("~> 1.2, >= 1.2.5", "gem")

    assert_equal "vers:gem/>=1.2.5|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.2.5")
    assert range.contains?("1.9.0")
    refute range.contains?("1.2.4")
    refute range.contains?("2.0.0")
    assert_gem_requirement_membership("~> 1.2, >= 1.2.5")
  end

  def test_parse_native_gem_comma_requirement_reverse_order
    range = @parser.parse_native(">= 1.2.5, ~> 1.2", "gem")

    assert_equal "vers:gem/>=1.2.5|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.9.0")
    refute range.contains?("1.2.0")
    refute range.contains?("2.0.0")
    assert_gem_requirement_membership(">= 1.2.5, ~> 1.2")
  end

  def test_parse_native_gem_multiple_pessimistic_comma_requirements
    range = @parser.parse_native("~> 1.2, ~> 1.4", "gem")

    assert_equal "vers:gem/>=1.4|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.4.0")
    assert range.contains?("1.9.0")
    refute range.contains?("1.3.9")
    refute range.contains?("2.0.0")
    assert_gem_requirement_membership("~> 1.2, ~> 1.4")
  end

  def test_parse_native_gem_pessimistic_with_exclusion
    range = @parser.parse_native("~> 1.2, != 1.5.0", "gem")

    assert_equal "vers:gem/>=1.2|!=1.5.0|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.2.0")
    assert range.contains?("1.6.0")
    refute range.contains?("1.5.0")
    refute range.contains?("2.0.0")
    assert_gem_requirement_membership("~> 1.2, != 1.5.0")
  end

  def test_parse_native_gem_comma_requirements_without_spaces
    range = @parser.parse_native("~>1.2,>=1.2.5", "gem")

    assert_equal "vers:gem/>=1.2.5|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.9.0")
    refute range.contains?("1.2.4")
    assert_gem_requirement_membership("~>1.2,>=1.2.5")
  end

  def test_parse_native_gem_comma_requirements_with_extra_spaces
    range = @parser.parse_native("~>  1.2 ,  >=  1.2.5", "gem")

    assert_equal "vers:gem/>=1.2.5|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.9.0")
    refute range.contains?("1.2.4")
    assert_gem_requirement_membership("~>  1.2 ,  >=  1.2.5")
  end

  def test_parse_native_gem_lone_pessimistic_unchanged
    range = @parser.parse_native("~> 1.2", "gem")

    assert_equal "vers:gem/>=1.2|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.2.0")
    assert range.contains?("1.9.9")
    refute range.contains?("1.1.9")
    refute range.contains?("2.0.0")
    assert_gem_requirement_membership("~> 1.2")
  end

  def test_parse_native_gem_comma_list_without_pessimistic
    range = @parser.parse_native(">= 1.2.5, < 2", "gem")

    assert_equal "vers:gem/>=1.2.5|<2", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.2.5")
    assert range.contains?("1.9.0")
    refute range.contains?("1.2.4")
    refute range.contains?("2.0.0")
    assert_gem_requirement_membership(">= 1.2.5, < 2")
  end

  def test_parse_native_gem_comma_list_empty_intersection
    range = @parser.parse_native(">= 3, < 2", "gem")

    assert range.empty?
    refute range.contains?("1.0")
    refute range.contains?("3.0")
  end

  def test_parse_native_gem_pessimistic_four_segment_lower_bound
    range = @parser.parse_native("~> 1.2.3, ~> 1.2.3.4", "gem")

    assert_equal "vers:gem/>=1.2.3.4|<1.2.4", @parser.to_vers_string(range, "gem")
    refute range.contains?("1.2.3")
    refute range.contains?("1.2.3.1")
    assert range.contains?("1.2.3.4")
    refute range.contains?("1.2.4")
    refute range.contains?("1.2.9")
    refute range.contains?("1.3.0")
  end

  def test_parse_native_gem_pessimistic_four_segment
    range = @parser.parse_native("~> 1.2.3.4", "gem")

    assert_equal "vers:gem/>=1.2.3.4|<1.2.4", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.2.3.4")
    refute range.contains?("1.2.4")
  end

  def test_parse_native_gem_pessimistic_trailing_zero_segment
    range = @parser.parse_native("~> 1.2.0", "gem")

    assert range.contains?("1.2.9")
    refute range.contains?("1.3.0")
  end

  def test_parse_native_gem_exact_version_excluded_is_empty
    range = @parser.parse_native("~> 1.2, = 1.2, != 1.2", "gem")

    assert range.empty?
    error = assert_raises(ArgumentError) { @parser.to_vers_string(range, "gem") }
    assert_equal "Cannot serialize an empty gem range", error.message
  end

  def test_parse_native_gem_exact_version_excluded_equivalent_is_empty
    range = @parser.parse_native("= 1.2, != 1.2.0", "gem")

    assert range.empty?
  end

  def test_parse_native_gem_exact_version_unrelated_exclusion_is_not_empty
    range = @parser.parse_native("= 1.2, != 1.5.0", "gem")

    refute range.empty?
    assert range.contains?("1.2")
  end

  def test_parse_native_gem_pessimistic_patch_with_comma_requirement
    range = @parser.parse_native("~> 1.2.3, >= 1.2.5", "gem")

    assert_equal "vers:gem/>=1.2.5|<1.3", @parser.to_vers_string(range, "gem")
    assert range.contains?("1.2.5")
    refute range.contains?("1.2.4")
    refute range.contains?("1.3.0")
  end

  def test_parse_native_gem_pessimistic_with_equality_and_less_than
    [
      ["= 1.2.5, ~> 1.2", "vers:gem/1.2.5"],
      ["~> 1.2, = 1.2.5", "vers:gem/1.2.5"],
      ["< 1.5, ~> 1.2", "vers:gem/>=1.2|<1.5"],
      ["~> 1.2, < 1.5", "vers:gem/>=1.2|<1.5"]
    ].each do |native, vers|
      range = @parser.parse_native(native, "gem")
      assert_equal vers, @parser.to_vers_string(range, "gem"), native
    end
  end

  def test_parse_native_gem_pessimistic_empty_intersection
    range = @parser.parse_native("~> 1.2, >= 2", "gem")

    assert range.empty?
    error = assert_raises(ArgumentError) { @parser.to_vers_string(range, "gem") }
    assert_equal "Cannot serialize an empty gem range", error.message
  end

  def test_parse_native_gem_pessimistic_comma_rejects_too_many_constraints
    native = (["~> 1.0"] + (["< 9"] * Vers::Parser::MAX_CONSTRAINTS)).join(", ")

    error = assert_raises(ArgumentError) { @parser.parse_native(native, "gem") }
    assert_equal "Too many constraints (> 64)", error.message
  end

  def test_parse_native_gem_pessimistic_expansion_respects_constraint_limit
    allowed = (["~> 1.2"] + (1..62).map { |i| "!= 1.5.#{i}" }).join(", ")
    range = @parser.parse_native(allowed, "gem")
    vers = @parser.to_vers_string(range, "gem")

    assert_equal 64, vers.delete_prefix("vers:gem/").split("|").length
    assert @parser.parse(vers).contains?("1.6.0")

    rejected = (["~> 1.2"] + (1..63).map { |i| "!= 1.5.#{i}" }).join(", ")
    error = assert_raises(ArgumentError) { @parser.parse_native(rejected, "gem") }
    assert_equal "Too many constraints (> 64)", error.message
  end

  def test_parse_native_gem_comma_list_serialized_length_limit
    rejected = padded_gem_exclusion_list(2040)
    assert_equal 2040, rejected.length
    error = assert_raises(ArgumentError) { @parser.parse_native(rejected, "gem") }
    assert_match(/too long/i, error.message)

    allowed = padded_gem_exclusion_list(2036)
    assert_equal 2036, allowed.length
    range = @parser.parse_native(allowed, "gem")
    vers = @parser.to_vers_string(range, "gem")
    assert_equal 2048, vers.length
    assert @parser.parse(vers).contains?("1.6.0")
  end

  def test_parse_native_gem_pessimistic_comma_rejects_empty_parts
    ["~> 1.2,, >= 1.2.5", "~> 1.2,", "~> 1.2, ", ", ~> 1.2"].each do |native|
      assert_raises(ArgumentError, native) { @parser.parse_native(native, "gem") }
    end
  end

  def test_parse_native_gem_pessimistic_comma_rejects_pipe
    assert_raises(ArgumentError) { @parser.parse_native("~> 1.2, < 1.5|>= 1.8", "gem") }
  end

  def test_parse_native_pypi_comma_separated
    range = @parser.parse_native(">=1.0,<2.0", "pypi")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_maven_brackets
    # [1.0,2.0] := >=1.0 <=2.0
    range = @parser.parse_native("[1.0,2.0]", "maven")
    assert range.contains?("1.0")
    assert range.contains?("1.5")
    assert range.contains?("2.0")
    refute range.contains?("0.9")
    refute range.contains?("2.1")
  end

  def test_parse_native_maven_parentheses
    # (1.0,2.0) := >1.0 <2.0
    range = @parser.parse_native("(1.0,2.0)", "maven")
    refute range.contains?("1.0")
    assert range.contains?("1.5")
    refute range.contains?("2.0")
  end

  def test_parse_native_maven_mixed_brackets
    # [1.0,2.0) := >=1.0 <2.0
    range = @parser.parse_native("[1.0,2.0)", "maven")
    assert range.contains?("1.0")
    assert range.contains?("1.5")
    refute range.contains?("2.0")
    
    # (1.0,2.0] := >1.0 <=2.0
    range2 = @parser.parse_native("(1.0,2.0]", "maven")
    refute range2.contains?("1.0")
    assert range2.contains?("1.5")
    assert range2.contains?("2.0")
  end

  def test_parse_native_maven_open_ranges
    # [1.0,) := >=1.0
    range = @parser.parse_native("[1.0,)", "maven")
    assert range.contains?("1.0")
    assert range.contains?("2.0")
    assert range.contains?("99.0")
    refute range.contains?("0.9")
    
    # (1.0,) := >1.0
    range2 = @parser.parse_native("(1.0,)", "maven")
    refute range2.contains?("1.0")
    assert range2.contains?("1.1")
    assert range2.contains?("2.0")
    
    # (,2.0] := <=2.0
    range3 = @parser.parse_native("(,2.0]", "maven")
    assert range3.contains?("0.5")
    assert range3.contains?("2.0")
    refute range3.contains?("2.1")
    
    # (,2.0) := <2.0
    range4 = @parser.parse_native("(,2.0)", "maven")
    assert range4.contains?("1.9")
    refute range4.contains?("2.0")
    refute range4.contains?("2.1")
  end

  def test_parse_native_maven_exact_version
    # [1.0] := exactly 1.0
    range = @parser.parse_native("[1.0]", "maven")
    assert range.contains?("1.0")
    refute range.contains?("1.0.1")
    refute range.contains?("0.9")
  end

  def test_parse_native_maven_simple_version
    # 1.0 := >=1.0 (minimum version in Maven)
    range = @parser.parse_native("1.0", "maven")
    assert range.contains?("1.0")
    assert range.contains?("1.1")
    assert range.contains?("2.0")
    refute range.contains?("0.9")
  end

  def test_parse_native_nuget_bracket_notation
    # NuGet uses same bracket notation as Maven
    # [1.0,2.0] := >=1.0 <=2.0
    range = @parser.parse_native("[1.0,2.0]", "nuget")
    assert range.contains?("1.0")
    assert range.contains?("1.5")
    assert range.contains?("2.0")
    refute range.contains?("0.9")
    refute range.contains?("2.1")
  end

  def test_parse_native_nuget_open_ranges
    # [1.0,) := >=1.0
    range = @parser.parse_native("[1.0,)", "nuget")
    assert range.contains?("1.0")
    assert range.contains?("2.0")
    assert range.contains?("99.0")
    refute range.contains?("0.9")
    
    # (,2.0) := <2.0
    range2 = @parser.parse_native("(,2.0)", "nuget")
    assert range2.contains?("1.9")
    refute range2.contains?("2.0")
    refute range2.contains?("2.1")
  end

  def test_parse_native_nuget_simple_version
    # 1.0 := >=1.0 (minimum version in NuGet, different from Maven exact)
    range = @parser.parse_native("1.0", "nuget")
    assert range.contains?("1.0")
    assert range.contains?("1.1")
    assert range.contains?("2.0")
    refute range.contains?("0.9")
  end

  def test_parse_native_nuget_mixed_brackets
    # [1.0,2.0) := >=1.0 <2.0
    range = @parser.parse_native("[1.0,2.0)", "nuget")
    assert range.contains?("1.0")
    assert range.contains?("1.5")
    refute range.contains?("2.0")
    
    # (1.0,2.0] := >1.0 <=2.0
    range2 = @parser.parse_native("(1.0,2.0]", "nuget")
    refute range2.contains?("1.0")
    assert range2.contains?("1.5")
    assert range2.contains?("2.0")
  end

  def test_parse_native_maven_union_ranges
    # Complex union range like in univers tests: "[2.0,2.3.1] , [2.4.0,2.12.2) , [2.13.0,2.15.0)"
    range = @parser.parse_native("[2.0,2.3.1] , [2.4.0,2.12.2) , [2.13.0,2.15.0)", "maven")
    
    # Should contain versions in each range
    assert range.contains?("2.0")      # first range start
    assert range.contains?("2.3.1")    # first range end (inclusive)
    assert range.contains?("2.4.0")    # second range start  
    assert range.contains?("2.12.1")   # second range before end
    assert range.contains?("2.13.0")   # third range start
    assert range.contains?("2.14.9")   # third range before end
    
    # Should not contain versions between ranges
    refute range.contains?("2.3.5")    # between first and second
    refute range.contains?("2.12.2")   # second range end (exclusive)
    refute range.contains?("2.12.5")   # between second and third
    refute range.contains?("2.15.0")   # third range end (exclusive)
    refute range.contains?("1.9")      # before all ranges
    refute range.contains?("3.0")      # after all ranges
  end

  def test_parse_native_maven_malformed_ranges
    # Test malformed bracket notation - should raise errors
    assert_raises(ArgumentError) do
      @parser.parse_native("(1.0.0]", "maven")  # mismatched brackets
    end
    
    assert_raises(ArgumentError) do
      @parser.parse_native("[1.0.0)", "maven")  # single version with mixed brackets should be exact
    end
  end

  def test_parse_native_debian
    range = @parser.parse_native(">> 1.0.0", "deb")
    # >> should be converted to >
    assert range.contains?("1.0.1")
    refute range.contains?("1.0.0")
  end

  def test_parse_native_unknown_scheme
    # Should fall back to generic constraint parsing
    range = @parser.parse_native(">=1.0.0", "unknown")
    assert range.contains?("1.0.0")
    assert range.contains?("2.0.0")
    refute range.contains?("0.9.0")
  end

  def test_npm_complex_range_patterns
    # Test patterns from semantic_range repository
    
    # Wildcards
    range1 = @parser.parse_native("*", "npm")
    assert range1.contains?("1.2.3")
    assert range1.contains?("0.0.1")
    
    # X-ranges
    range2 = @parser.parse_native("1.2.x", "npm")
    assert range2.contains?("1.2.3")
    assert range2.contains?("1.2.99")
    refute range2.contains?("1.3.0")
    refute range2.contains?("1.1.9")
    
    # OR logic with ||
    range3 = @parser.parse_native("1.2.x || 2.x", "npm")
    assert range3.contains?("1.2.3")  # matches first part
    assert range3.contains?("2.1.0")  # matches second part
    refute range3.contains?("1.1.0")  # matches neither
    refute range3.contains?("3.0.0")  # matches neither
  end

  def test_npm_prerelease_handling
    # Caret with prerelease
    range1 = @parser.parse_native("^1.2.3-beta.4", "npm")
    assert range1.contains?("1.2.3")
    assert range1.contains?("1.9.0")
    refute range1.contains?("2.0.0")
    refute range1.contains?("1.2.2")
    
    # Prerelease in hyphen ranges
    range2 = @parser.parse_native("1.2.3-pre - 2.4.3-pre", "npm")
    assert range2.contains?("1.2.3")
    assert range2.contains?("2.0.0")
    assert range2.contains?("2.4.3-pre")
    refute range2.contains?("1.2.2")
    refute range2.contains?("2.5.0")
  end

  def test_npm_edge_cases
    # Empty range should be unbounded
    range1 = @parser.parse_native("", "npm")
    assert range1.contains?("1.0.0")
    
    # Space-separated AND constraints
    range2 = @parser.parse_native(">=1.2.3 <2.0.0", "npm")
    assert range2.contains?("1.2.3")
    assert range2.contains?("1.9.9")
    refute range2.contains?("2.0.0")
    refute range2.contains?("1.2.2")
    
    # Multiple space-separated constraints (NPM style)
    range3 = @parser.parse_native(">=1.0.0 <2.0.0", "npm")
    assert range3.contains?("1.0.0")
    assert range3.contains?("1.4.9")
    assert range3.contains?("1.5.0")
    refute range3.contains?("2.0.0")
  end

  def test_invalid_range_handling
    # Test that invalid ranges are handled gracefully
    assert_raises(ArgumentError) do
      @parser.parse_native("blerg", "npm")
    end
    
    # Git URLs should be invalid
    assert_raises(ArgumentError) do
      @parser.parse_native("git+https://github.com/foo/bar", "npm")
    end
  end

  def test_to_vers_string_basic
    range = Vers::VersionRange.new([Vers::Interval.new(min: "1.2.3", max: "2.0.0", max_inclusive: false)])
    vers_string = @parser.to_vers_string(range, "npm")
    assert_equal "vers:npm/>=1.2.3|<2.0.0", vers_string
  end

  def test_to_vers_string_exact
    range = Vers::VersionRange.exact("1.2.3")
    vers_string = @parser.to_vers_string(range, "gem")
    assert_equal "vers:gem/1.2.3", vers_string
  end

  def test_to_vers_string_percent_encodes_reserved_version_characters
    range = Vers::VersionRange.exact("1.0/0", scheme: "generic")
    vers_string = @parser.to_vers_string(range, "generic")

    assert_equal "vers:generic/1.0%2F0", vers_string
    assert @parser.parse(vers_string, require_canonical_order: true).contains?("1.0/0")
  end

  def test_parse_rejects_an_uppercase_vers_type
    error = assert_raises(ArgumentError) do
      @parser.parse("vers:NPM/1.0.0", require_canonical_order: true)
    end

    assert_equal "non-canonical VERS: type must be lowercase", error.message
  end

  def test_parse_rejects_unencoded_reserved_version_characters
    error = assert_raises(ArgumentError) do
      @parser.parse("vers:generic/1*2", require_canonical_order: true)
    end

    assert_equal "non-canonical VERS: reserved characters in version must be percent-encoded", error.message
  end

  def test_parse_rejects_duplicate_versions_in_strict_mode
    error = assert_raises(ArgumentError) do
      @parser.parse("vers:npm/<1.0.0|>=1.0.0", require_canonical_order: true)
    end

    assert_equal "non-canonical VERS: duplicate versions are not permitted", error.message
  end

  def test_parse_native_rejects_unsatisfiable_npm_space_intersection
    error = assert_raises(ArgumentError) do
      @parser.parse_native("1.1.2 1.2.2", "npm")
    end

    assert_equal "space-separated npm comparators are intersected: =1.1.2 and =1.2.2 match no version", error.message
  end

  def test_parse_native_rejects_disjoint_npm_space_comparators
    error = assert_raises(ArgumentError) do
      @parser.parse_native(">=2.0.0 <1.0.0", "npm")
    end

    assert_equal "space-separated npm comparators are intersected: >=2.0.0 and <1.0.0 match no version", error.message
  end

  def test_parse_native_rejects_unsatisfiable_cargo_intersection
    error = assert_raises(ArgumentError) do
      @parser.parse_native("=1.1.2, =1.2.2", "cargo")
    end

    assert_equal "comma-separated cargo comparators are intersected: =1.1.2 and =1.2.2 match no version", error.message
  end

  def test_parse_native_rejects_disjoint_cargo_caret_comparators
    error = assert_raises(ArgumentError) do
      @parser.parse_native("0.1.2, 0.2.0", "cargo")
    end

    assert_equal "comma-separated cargo comparators are intersected: ^0.1.2 and ^0.2.0 match no version", error.message
  end

  def test_parse_native_intersects_npm_space_comparators
    range = @parser.parse_native(">=5.0.3 >=4.2.1", "npm")

    assert_equal "vers:npm/>=5.0.3", @parser.to_vers_string(range, "npm")
  end

  def test_to_vers_string_normalizes_semver_based_versions
    range = Vers::VersionRange.exact("1.2", scheme: "npm")

    assert_equal "vers:npm/1.2.0", @parser.to_vers_string(range, "npm")
  end

  def test_to_vers_string_unbounded
    range = Vers::VersionRange.unbounded
    vers_string = @parser.to_vers_string(range, "pypi")
    assert_equal "vers:pypi/*", vers_string
  end

  def test_to_vers_string_empty
    range = Vers::VersionRange.empty
    vers_string = @parser.to_vers_string(range, "npm")
    assert_equal "vers:npm/", vers_string
  end

  def test_caret_range_edge_cases
    # ^0.2.3 := >=0.2.3 <0.3.0
    range = @parser.parse_native("^0.2.3", "npm")
    assert range.contains?("0.2.3")
    assert range.contains?("0.2.9")
    refute range.contains?("0.3.0")
    refute range.contains?("0.1.0")
    
    # ^0.0.3 := >=0.0.3 <0.0.4
    range2 = @parser.parse_native("^0.0.3", "npm")
    assert range2.contains?("0.0.3")
    refute range2.contains?("0.0.4")
    refute range2.contains?("0.0.2")
  end

  def test_tilde_range_edge_cases
    # ~1 := >=1.0.0 <2.0.0
    range = @parser.parse_native("~1", "npm")
    assert range.contains?("1.0.0")
    assert range.contains?("1.9.9")
    refute range.contains?("2.0.0")
  end

  def test_pessimistic_range_edge_cases
    # ~> 1 := >= 1.0.0, < 2.0.0
    range = @parser.parse_native("~> 1", "gem")
    assert range.contains?("1.0.0")
    assert range.contains?("1.9.9")
    refute range.contains?("2.0.0")
  end

  # Hex/Elixir tests

  def test_parse_native_hex_pessimistic_patch
    # ~> 1.2.3 := >= 1.2.3, < 1.3.0
    range = @parser.parse_native("~> 1.2.3", "hex")
    assert range.contains?("1.2.3")
    assert range.contains?("1.2.9")
    refute range.contains?("1.3.0")
    refute range.contains?("1.2.2")
  end

  def test_parse_native_hex_pessimistic_minor
    # ~> 2.0 := >= 2.0.0, < 3.0.0
    range = @parser.parse_native("~> 2.0", "hex")
    assert range.contains?("2.0.0")
    assert range.contains?("2.9.9")
    refute range.contains?("3.0.0")
    refute range.contains?("1.9.9")
  end

  def test_parse_native_hex_pessimistic_minor_nonzero
    # ~> 2.1 := >= 2.1.0, < 3.0.0
    range = @parser.parse_native("~> 2.1", "hex")
    assert range.contains?("2.1.0")
    assert range.contains?("2.9.9")
    refute range.contains?("3.0.0")
    refute range.contains?("2.0.9")
  end

  def test_parse_native_hex_exact_match
    range = @parser.parse_native("== 1.2.3", "hex")
    assert range.contains?("1.2.3")
    refute range.contains?("1.2.4")
    refute range.contains?("1.2.2")
  end

  def test_parse_native_hex_comparison_operators
    range = @parser.parse_native(">= 1.0.0", "hex")
    assert range.contains?("1.0.0")
    assert range.contains?("2.0.0")
    refute range.contains?("0.9.0")

    range = @parser.parse_native("> 1.0.0", "hex")
    refute range.contains?("1.0.0")
    assert range.contains?("1.0.1")

    range = @parser.parse_native("<= 2.0.0", "hex")
    assert range.contains?("2.0.0")
    assert range.contains?("1.0.0")
    refute range.contains?("2.0.1")

    range = @parser.parse_native("< 2.0.0", "hex")
    refute range.contains?("2.0.0")
    assert range.contains?("1.9.9")
  end

  def test_parse_native_hex_not_equal
    range = @parser.parse_native("!= 1.5.0", "hex")
    assert range.contains?("1.4.0")
    assert range.contains?("1.6.0")
    refute range.contains?("1.5.0")
  end

  def test_parse_native_hex_and_conjunction
    range = @parser.parse_native(">= 1.0.0 and < 2.0.0", "hex")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_hex_comma_separated_conjunction
    range = @parser.parse_native(">= 3.6.3, <= 3.7.0", "hex")
    assert range.contains?("3.6.3")
    assert range.contains?("3.7.0")
    refute range.contains?("3.6.2")
    refute range.contains?("3.7.1")
  end

  def test_parse_native_hex_or_disjunction
    range = @parser.parse_native("~> 1.0 or ~> 2.0", "hex")
    assert range.contains?("1.5.0")
    assert range.contains?("2.5.0")
    refute range.contains?("3.0.0")
  end

  def test_parse_native_hex_combined_and_or
    # ~> 1.0 and != 1.5.0 means >= 1.0.0 and < 2.0.0 but not 1.5.0
    range = @parser.parse_native("~> 1.0 and != 1.5.0", "hex")
    assert range.contains?("1.0.0")
    assert range.contains?("1.4.0")
    assert range.contains?("1.6.0")
    refute range.contains?("1.5.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_hex_elixir_scheme_alias
    range = @parser.parse_native("~> 1.2.3", "elixir")
    assert range.contains?("1.2.3")
    assert range.contains?("1.2.9")
    refute range.contains?("1.3.0")
  end

  def test_parse_vers_uri_hex
    range = @parser.parse("vers:hex/>=1.0.0|<2.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("2.0.0")
    refute range.contains?("0.9.0")
  end

  def test_npm_space_between_operator_and_version
    range = @parser.parse_native("< 2.0.0", "npm")
    assert range.contains?("1.0.0")
    refute range.contains?("2.0.0")
    refute range.contains?("3.0.0")
  end

  def test_npm_space_between_operators_compound
    range = @parser.parse_native(">= 1.0.0 < 2.0.0", "npm")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_npm_space_between_lte_operator
    range = @parser.parse_native("<= 1.5.0", "npm")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("1.5.1")
  end

  def test_generic_native_comma_separated_constraints
    range = @parser.parse_native(">= 1.0.0, < 2.0.0", "generic")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_generic_native_comma_separated_three_constraints
    range = @parser.parse_native(">= 1.0.0, < 3.0.0, !=2.0.0", "generic")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("2.0.0")
    refute range.contains?("3.0.0")
  end

  def test_round_trip_npm_caret
    range = @parser.parse_native("^1.2.3", "npm")
    vers = @parser.to_vers_string(range, "npm")
    assert_equal "vers:npm/>=1.2.3|<2.0.0", vers
  end

  def test_round_trip_npm_space_separated
    range = @parser.parse_native(">=1.0.0 <2.0.0", "npm")
    vers = @parser.to_vers_string(range, "npm")
    assert_equal "vers:npm/>=1.0.0|<2.0.0", vers
  end

  def test_round_trip_npm_comparator_without_v_prefix
    range = @parser.parse_native(">=v2.0.0-alpha8", "npm")

    assert_equal "vers:npm/>=2.0.0-alpha8", @parser.to_vers_string(range, "npm")
  end

  def test_round_trip_gem_pessimistic
    range = @parser.parse_native("~> 1.2.3", "gem")
    vers = @parser.to_vers_string(range, "gem")
    assert_equal "vers:gem/>=1.2.3|<1.3", vers
  end

  def test_round_trip_reparse_equivalence
    range = @parser.parse_native("^1.2.3", "npm")
    vers = @parser.to_vers_string(range, "npm")
    reparsed = @parser.parse(vers)

    assert reparsed.contains?("1.2.3")
    assert reparsed.contains?("1.9.0")
    refute reparsed.contains?("2.0.0")
    refute reparsed.contains?("1.2.2")
  end

  # Cargo tests (delegates to npm parsing)

  def test_parse_native_cargo_caret
    range = @parser.parse_native("^1.2.3", "cargo")
    assert range.contains?("1.2.3")
    assert range.contains?("1.9.9")
    refute range.contains?("2.0.0")
    refute range.contains?("1.2.2")
  end

  def test_parse_native_cargo_tilde
    range = @parser.parse_native("~1.2.3", "cargo")
    assert range.contains?("1.2.3")
    assert range.contains?("1.2.9")
    refute range.contains?("1.3.0")
  end

  def test_parse_native_cargo_hyphen
    range = @parser.parse_native("1.0.0 - 2.0.0", "cargo")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    assert range.contains?("2.0.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.1")
  end

  def test_parse_native_cargo_x_range
    range = @parser.parse_native("1.x", "cargo")
    assert range.contains?("1.0.0")
    assert range.contains?("1.9.9")
    refute range.contains?("2.0.0")
    refute range.contains?("0.9.0")
  end

  def test_parse_native_cargo_or
    range = @parser.parse_native("^1.0.0 || ^2.0.0", "cargo")
    assert range.contains?("1.5.0")
    assert range.contains?("2.5.0")
    refute range.contains?("3.0.0")
  end

  def test_parse_native_cargo_space_separated_and
    range = @parser.parse_native(">=1.0.0 <2.0.0", "cargo")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_cargo_comma_separated_and
    range = @parser.parse_native(">= 2.1.0, < 2.41.0", "cargo")
    assert range.contains?("2.1.0")
    assert range.contains?("2.40.0")
    refute range.contains?("2.0.0")
    refute range.contains?("2.41.0")
  end

  def test_parse_native_cargo_comma_without_spaces
    range = @parser.parse_native(">=1.0.0,<2.0.0", "cargo")
    assert range.contains?("1.5.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_cargo_bare_version_is_caret
    range = @parser.parse_native("1.2.3", "cargo")
    assert range.contains?("1.2.3")
    assert range.contains?("1.9.0")
    refute range.contains?("2.0.0")
    refute range.contains?("1.2.2")
  end

  def test_parse_native_cargo_bare_partial_version_is_caret
    range = @parser.parse_native("1.2", "cargo")
    assert range.contains?("1.2.0")
    assert range.contains?("1.9.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_cargo_bare_zero_major
    range = @parser.parse_native("0.2.3", "cargo")
    assert range.contains?("0.2.3")
    assert range.contains?("0.2.9")
    refute range.contains?("0.3.0")
  end

  # Go module tests

  def test_parse_native_go_comma_separated
    range = @parser.parse_native(">=1.0.0, <2.0.0", "go")
    assert range.contains?("1.0.0")
    assert range.contains?("1.5.0")
    refute range.contains?("0.9.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_go_v_prefix
    range = @parser.parse_native(">=v1.0.0, <v2.0.0", "go")
    assert range.contains?("v1.0.0")
    assert range.contains?("v1.5.0")
    refute range.contains?("v0.9.0")
    refute range.contains?("v2.0.0")
  end

  def test_go_v_prefixed_versions_against_unprefixed_bounds
    range = @parser.parse_native(">= 1.0.0, < 2.0.0", "go")
    assert range.contains?("v1.0.0")
    assert range.contains?("v1.5.0")
    refute range.contains?("v0.9.0")
    refute range.contains?("v2.0.0")

    assert Vers.satisfies?("v1.5.0", ">= 1.0.0, < 2.0.0", "go")
    refute Vers.satisfies?("v0.5.0", ">= 1.0.0", "go")
    refute Vers.satisfies?("v2.5.0", "< 2.0.0", "go")
    assert_equal 0, Vers.compare_with_scheme("v1.0.0", "1.0.0", "go")
    assert_equal(-1, Vers.compare_with_scheme("v1.5.0", "2.0.0", "go"))
    assert_equal 1, Vers.compare_with_scheme("2.0.0", "v1.5.0", "go")
    assert_equal 0, Vers.compare_with_scheme("v1.0.0", "01.0.0", "go")
  end

  def test_parse_native_go_standard_operators
    range = @parser.parse_native(">1.0.0", "go")
    refute range.contains?("1.0.0")
    assert range.contains?("1.0.1")

    range = @parser.parse_native("<=2.0.0", "go")
    assert range.contains?("2.0.0")
    assert range.contains?("1.0.0")
    refute range.contains?("2.0.1")
  end

  def test_parse_native_go_single_constraint
    range = @parser.parse_native(">=1.5.0", "go")
    assert range.contains?("1.5.0")
    assert range.contains?("2.0.0")
    refute range.contains?("1.4.9")
  end

  def test_parse_native_go_exclusion
    range = @parser.parse_native(">=1.0.0, !=1.5.0, <2.0.0", "go")
    assert range.contains?("1.0.0")
    assert range.contains?("1.4.0")
    assert range.contains?("1.6.0")
    refute range.contains?("1.5.0")
    refute range.contains?("2.0.0")
  end

  def test_parse_native_go_golang_alias
    range = @parser.parse_native(">=1.0.0, <2.0.0", "golang")
    assert range.contains?("1.5.0")
    refute range.contains?("2.0.0")
  end

  def test_round_trip_go_v_prefix
    range = @parser.parse_native(">=v1.0.0, <v2.0.0", "go")
    vers = @parser.to_vers_string(range, "go")
    reparsed = @parser.parse(vers)

    assert reparsed.contains?("v1.0.0")
    assert reparsed.contains?("v1.5.0")
    refute reparsed.contains?("v2.0.0")
  end

  def padded_gem_exclusion_list(target_length)
    parts = ["~>1.2"] + (1..62).map { |i| "!=1.0.#{i}" }
    extras = Array.new(62, 0)
    native = parts.join(",")
    index = 0
    while native.length < target_length
      slot = index % 62
      extras[slot] += 1
      parts[slot + 1] = "!=1.0.#{slot + 1}#{".0" * extras[slot]}"
      native = parts.join(",")
      index += 1
    end
    native
  end

  def assert_gem_requirement_membership(native)
    require "rubygems"

    range = @parser.parse_native(native, "gem")
    requirement = Gem::Requirement.new(*native.split(",").map(&:strip))
    versions = %w[1.0.0 1.1.9 1.2.0 1.2.3 1.2.4 1.2.5 1.3.0 1.3.9 1.4.0 1.5.0 1.6.0 1.9.0 1.9.9 2.0.0 2.1.0]

    versions.each do |version|
      expected = requirement.satisfied_by?(Gem::Version.new(version))
      assert_equal expected, range.contains?(version),
        "#{native.inspect} membership for #{version} should match Gem::Requirement"
    end
  end
end
