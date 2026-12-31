# frozen_string_literal: true

require_relative 'interval'
require_relative 'version'

module Vers
  class VersionRange
    VALIDATED_CONTAINMENT_SCHEMES = %w[bazel cargo composer freebsd go hex npm opam pub pypi semver].freeze

    attr_reader :intervals, :raw_constraints, :scheme, :exclusions

    def initialize(intervals = [], raw_constraints: nil, scheme: nil, exclusions: [])
      canonical_scheme = Scheme.canonical(scheme)
      interval_schemes = intervals.compact.map(&:scheme).compact.map { |value| Scheme.canonical(value) }.uniq
      if interval_schemes.length > 1 || (canonical_scheme && interval_schemes.any? { |value| value != canonical_scheme })
        raise ArgumentError, "Cannot combine different version range schemes"
      end

      @scheme = canonical_scheme || interval_schemes.first
      @intervals = intervals.select { |interval| interval && !interval.empty? }.map { |interval| interval.with_scheme(@scheme) }
      if @scheme
        @intervals.sort! { |a, b| compare_interval_bounds(a, b) }
      else
        @intervals.sort_by! { |i| [i.min || '', i.max || ''] }
      end
      @raw_constraints = raw_constraints
      @exclusions = exclusions.dup
      merge_overlapping_intervals!
    end

    def self.empty(scheme: nil)
      new([], scheme: scheme)
    end

    def self.unbounded(scheme: nil)
      new([Interval.unbounded(scheme: scheme)], scheme: scheme)
    end

    def self.exact(version, scheme: nil)
      new([Interval.exact(version, scheme: scheme)], scheme: scheme)
    end

    def self.greater_than(version, inclusive: false, scheme: nil)
      new([Interval.greater_than(version, inclusive: inclusive, scheme: scheme)], scheme: scheme)
    end

    def self.less_than(version, inclusive: false, scheme: nil)
      new([Interval.less_than(version, inclusive: inclusive, scheme: scheme)], scheme: scheme)
    end

    def empty?
      return true if intervals.empty?
      return false if exclusions.empty?

      intervals.all? do |interval|
        exact_interval?(interval) && exclusions.any? { |excluded| excluded_version?(interval.min, excluded) }
      end
    end

    def unbounded?
      exclusions.empty? && intervals.length == 1 && intervals.first.unbounded?
    end

    def contains?(version, include_prerelease: false)
      if VALIDATED_CONTAINMENT_SCHEMES.include?(scheme) && !Version.valid?(version, scheme)
        return false
      end
      return false if exclusions.any? { |excluded| excluded_version?(version, excluded) }

      intervals.any? do |interval|
        contains = if scheme == "composer"
                     composer_interval_contains?(interval, version)
                   elsif scheme == "pypi"
                     pypi_interval_contains?(interval, version)
                   elsif scheme == "gem"
                     gem_interval_contains?(interval, version)
                   else
                     interval.contains?(version)
                   end
        contains && (include_prerelease || prerelease_allowed?(interval, version))
      end
    end

    def composer_interval_contains?(interval, version)
      candidate_branch = ComposerVersion.branch?(version)
      minimum_branch = interval.min && ComposerVersion.branch?(interval.min)
      maximum_branch = interval.max && ComposerVersion.branch?(interval.max)
      return interval.contains?(version) unless candidate_branch || minimum_branch || maximum_branch
      return true if interval.unbounded?

      candidate_branch && minimum_branch && maximum_branch &&
        interval.min_inclusive && interval.max_inclusive && interval.min == interval.max && version == interval.min
    end

    def pypi_interval_contains?(interval, version)
      if interval.min && interval.max && interval.min_inclusive && interval.max_inclusive &&
          PyPIVersion.compare(interval.min, interval.max).zero?
        return PyPIVersion.specifier_equal?(version, interval.min)
      end
      return false unless interval.contains?(version)

      candidate = PyPIVersion.parse(version)
      return false unless candidate

      if interval.min && !interval.min_inclusive
        bound = PyPIVersion.parse(interval.min)
        if bound
          return false if PyPIVersion.specifier_equal?(version, interval.min)

          without_post = PyPIVersion.without_post_and_dev(candidate)
          if candidate.post_number && PyPIVersion.versions_equal?(without_post, bound, ignore_local: true)
            return false
          end
        end
      end

      if interval.max && !interval.max_inclusive
        bound = PyPIVersion.parse(interval.max)
        if bound
          bound_is_release = bound.pre_tag.nil? && bound.post_number.nil? && bound.dev_number.nil?
          if bound_is_release && PyPIVersion.same_release?(candidate, bound) &&
              (!candidate.pre_tag.nil? || !candidate.dev_number.nil?)
            return false
          end

          without_dev = PyPIVersion.without_dev(candidate)
          if candidate.dev_number && PyPIVersion.versions_equal?(without_dev, bound, ignore_local: true)
            return false
          end
        end
      end

      true
    end

    def gem_interval_contains?(interval, version)
      return false unless interval.contains?(version)
      return true unless interval.exclude_max_prereleases
      return true unless interval.max && !interval.max_inclusive
      return true unless GemVersion.prerelease?(version)

      Version.compare_for_range(gem_release_version(version), interval.max, "gem").negative?
    end

    def gem_release_version(version)
      segments = GemVersion.parse(version).take_while(&:numeric)
      return "0" if segments.empty?

      segments.map(&:value).join(".")
    end

    def prerelease_allowed?(interval, version)
      return true unless %w[npm cargo].include?(scheme)

      candidate = SemverVersion.parse(version.to_s.strip)
      return false unless candidate
      return true if candidate.prerelease.empty?

      [interval.min, interval.max].compact.any? do |bound|
        parsed_bound = SemverVersion.parse(bound.to_s.strip)
        next false unless parsed_bound && !parsed_bound.prerelease.empty?

        candidate.core.zip(parsed_bound.core).all? do |candidate_part, bound_part|
          VersionComparison.compare_numbers(candidate_part, bound_part).zero?
        end
      end
    end

    def excluded_version?(version, excluded)
      if scheme == "pypi"
        PyPIVersion.specifier_equal?(version, excluded)
      elsif scheme == "composer" && (ComposerVersion.branch?(version) || ComposerVersion.branch?(excluded))
        version == excluded
      else
        Version.compare_with_scheme(version, excluded, scheme).zero?
      end
    end

    def intersect(other)
      merged_scheme = compatible_scheme(other)
      result_intervals = []

      intervals.each do |interval1|
        other.intervals.each do |interval2|
          intersection = intersect_intervals(interval1, interval2, merged_scheme)
          result_intervals << intersection unless intersection.empty?
        end
      end

      combined_raw = (raw_constraints || intervals) + (other.raw_constraints || other.intervals)
      self.class.new(
        result_intervals,
        raw_constraints: combined_raw,
        scheme: merged_scheme,
        exclusions: exclusions + other.exclusions
      )
    end

    def intersect_intervals(left, right, comparison_scheme)
      return left.intersect(right) unless comparison_scheme == "pypi"

      left = left.with_scheme(comparison_scheme)
      right = right.with_scheme(comparison_scheme)
      left_exact = exact_interval?(left)
      right_exact = exact_interval?(right)
      return left.intersect(right) unless left_exact || right_exact

      if left_exact && right_exact
        left_contains_right = pypi_interval_contains?(left, right.min)
        right_contains_left = pypi_interval_contains?(right, left.min)
        return right if left_contains_right && !right_contains_left
        return left if right_contains_left
        return left if left_contains_right

        return Interval.empty(scheme: comparison_scheme)
      end

      exact = left_exact ? left : right
      other_interval = left_exact ? right : left
      return exact if pypi_interval_contains?(other_interval, exact.min)

      Interval.empty(scheme: comparison_scheme)
    end

    def exact_interval?(interval)
      interval.min && interval.max && interval.min_inclusive && interval.max_inclusive &&
        Version.compare_for_range(interval.min, interval.max, interval.scheme || scheme).zero?
    end

    def union(other)
      merged_scheme = compatible_scheme(other)
      combined_raw = (raw_constraints || intervals) + (other.raw_constraints || other.intervals)
      left = with_scheme(merged_scheme)
      right = other.with_scheme(merged_scheme)
      combined_exclusions = []
      left.exclusions.each do |excluded|
        combined_exclusions << excluded unless right.contains?(excluded)
      end
      right.exclusions.each do |excluded|
        next if left.contains?(excluded) || combined_exclusions.include?(excluded)

        combined_exclusions << excluded
      end
      self.class.new(
        intervals + other.intervals,
        raw_constraints: combined_raw,
        scheme: merged_scheme,
        exclusions: combined_exclusions
      )
    end

    def with_scheme(value)
      canonical = Scheme.canonical(value)
      if scheme && canonical && scheme != canonical
        raise ArgumentError, "Cannot combine #{scheme} and #{canonical} version ranges"
      end
      return self if scheme == canonical

      self.class.new(intervals, raw_constraints: raw_constraints, scheme: canonical, exclusions: exclusions)
    end

    def compatible_scheme(other)
      if scheme && other.scheme && scheme != other.scheme
        raise ArgumentError, "Cannot combine #{scheme} and #{other.scheme} version ranges"
      end

      scheme || other.scheme
    end

    def complement
      unless exclusions.empty?
        base = self.class.new(intervals, scheme: scheme).complement
        exclusions.each do |excluded|
          base = base.union(self.class.exact(excluded, scheme: scheme))
        end
        return base
      end

      return self.class.unbounded(scheme: @scheme) if empty?
      return self.class.empty(scheme: @scheme) if unbounded?

      result_intervals = []

      sorted_intervals = if @scheme
                           intervals.sort { |a, b| compare_interval_bounds(a, b) }
                         else
                           intervals.sort_by { |i| i.min || '' }
                         end

      first_interval = sorted_intervals.first
      if first_interval.min
        result_intervals << Interval.new(
          max: first_interval.min,
          max_inclusive: !first_interval.min_inclusive,
          scheme: @scheme
        )
      end

      sorted_intervals.each_cons(2) do |curr, next_interval|
        if curr.max && next_interval.min
          comparison = version_compare(curr.max, next_interval.min)
          if comparison < 0 || (comparison == 0 && (!curr.max_inclusive || !next_interval.min_inclusive))
            result_intervals << Interval.new(
              min: curr.max,
              max: next_interval.min,
              min_inclusive: !curr.max_inclusive,
              max_inclusive: !next_interval.min_inclusive,
              scheme: @scheme
            )
          end
        end
      end

      last_interval = sorted_intervals.last
      if last_interval.max
        result_intervals << Interval.new(
          min: last_interval.max,
          min_inclusive: !last_interval.max_inclusive,
          scheme: @scheme
        )
      end

      self.class.new(result_intervals, scheme: @scheme)
    end

    def exclude(version)
      return self unless contains?(version)

      self.class.new(
        intervals,
        raw_constraints: raw_constraints,
        scheme: scheme,
        exclusions: exclusions + [version]
      )
    end

    def to_s
      return "∅" if empty?
      return intervals.map(&:to_s).join(" ∪ ")
    end

    private

    def merge_overlapping_intervals!
      return if intervals.length <= 1

      merged = []
      current = intervals.first

      intervals[1..-1].each do |interval|
        union_result = current.union(interval)
        if union_result
          current = union_result
        else
          merged << current
          current = interval
        end
      end

      merged << current
      @intervals = merged
    end

    def version_compare(a, b)
      return 0 if a == b
      return -1 if a.nil?
      return 1 if b.nil?

      Version.compare_for_range(a, b, @scheme)
    end

    def compare_interval_bounds(a, b)
      min_a = a.min
      min_b = b.min
      min_cmp = if min_a.nil? && min_b.nil?
                  0
                elsif min_a.nil?
                  -1
                elsif min_b.nil?
                  1
                else
                  version_compare(min_a, min_b)
                end
      return min_cmp unless min_cmp == 0

      max_a = a.max
      max_b = b.max
      if max_a.nil? && max_b.nil?
        0
      elsif max_a.nil?
        1
      elsif max_b.nil?
        -1
      else
        version_compare(max_a, max_b)
      end
    end
  end
end
