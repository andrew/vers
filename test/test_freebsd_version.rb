# frozen_string_literal: true

require "test_helper"

class TestFreeBSDVersion < Minitest::Test
  def test_epoch_precedes_port_version_and_revision_breaks_ties
    versions = %w[2.0 1.0,1 1.0_9,1 1.0_10,1 1.0.1,1 1.0,2]
    versions.each_cons(2) do |left, right|
      assert_equal(-1, Vers.compare_with_scheme(left, right, "freebsd"))
      assert_equal 1, Vers.compare_with_scheme(right, left, "freebsd")
    end
  end

  def test_overflow_saturates_at_the_pkg_integer_limit
    assert_equal 0, Vers.compare_with_scheme("1,100000000000000000000", "1,18446744073709551615", "freebsd")
    assert_equal 0, Vers.compare_with_scheme("1_100000000000000000000", "1_18446744073709551615", "freebsd")
    assert_equal 0, Vers.compare_with_scheme("9223372036854775808", "9223372036854775807", "freebsd")
  end

  def test_pkg_components
    [%w[10alpha 10.a], %w[1.d2 1.Development2], %w[10a1b2 10a1.b2],
     %w[10 10.0.0], %w[1..2 1.2], %w[1+1 1.0+1]].each do |left, right|
      assert_equal 0, Vers.compare_with_scheme(left, right, "freebsd")
    end
    [%w[10alpha 10], %w[10 10a], %w[2.* 2pl1], %w[1+2 1.1+1]].each do |left, right|
      assert_equal(-1, Vers.compare_with_scheme(left, right, "freebsd"))
    end
  end

  def test_native_ranges_and_vers_round_trip
    [
      ["< 2,1 || >= 1,1", "3,1", true],
      [">= 1, < 2 || >= 1.5, < 3", "4", false],
      [">= 1, < 10 || >= 2, < 3", "11", false],
      ["!= 1 || != 2", "1", true],
      [">= 1.6, <= 1.6.15 || >= 1.5, <= 1.6.9", "0", false],
      ["< 1 || > 1, != 2", "2", false],
      ["< 152.0.0,2", "152.0.0,1", true],
      [">= 1.0,1, < 1.0_2,1", "1.0_1,1", true],
      [">= 1.0,1,< 1.0_2,1", "1.0_2,1", false],
      [">= 1.0,1, < 1.0_2,1", "2.0", false],
      ["< 1,1 || >= 2,1", "3,1", true],
      ["< 1,1 || >= 2,1", "1.5,1", false],
      ["< 2.*,1", "2alpha1,1", false],
      ["<= 1.0_2,1, != 1.0_1,1", "1.0_1,1", false],
      ["= 1.0,1", "1,1", true],
      ["< 1.0", "1.0rc1", true],
      ["< 1.0", "1.0,bad", false]
    ].each do |constraint, version, expected|
      assert_equal expected, Vers.satisfies?(version, constraint, "freebsd"), constraint
      range = Vers.parse_native(constraint, "freebsd")
      uri = Vers.to_vers_string(range, "freebsd")
      assert_equal expected, Vers.parse(uri).contains?(version), uri
    end
  end

  def test_empty_range_cannot_be_serialized_as_an_unbounded_uri
    empty = Vers.parse_native(">= 2,1, < 1,1", "freebsd")
    assert empty.empty?
    assert_raises(ArgumentError) { Vers.to_vers_string(empty, "freebsd") }
  end

  def test_validation_and_release_classification
    assert_equal "1.0rc2_1,2", Vers.clean("1.0rc2_1,2", "freebsd")
    assert Vers.prerelease?("1.0rc2_1,2", "freebsd")
    assert Vers.stable?("1.0_1,2", "freebsd")
    ["1,bad", "1_", "1,", "1_2,bad", "1,2, <", "< 2 ||"].each do |invalid|
      assert_raises(ArgumentError) { Vers.parse_native(invalid, "freebsd") }
    end
  end

  def test_constraint_limit_counts_bounds_across_alternatives
    bounds = Array.new(Vers::Parser::MAX_CONSTRAINTS, "!= 1,1")
    assert Vers.satisfies?("2,1", bounds.join(", "), "freebsd")
    assert_raises(ArgumentError) { Vers.satisfies?("2,1", bounds.join(", ") + " || 2,1", "freebsd") }
  end
end
