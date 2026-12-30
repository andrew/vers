# frozen_string_literal: true

require "strscan"

module Vers
  module FreeBSDVersion
    extend self

    # VuXML also contains historical suffixes such as 1.1.1t,1_2 and 8,0,0.
    PATTERN = /\A[a-zA-Z0-9*][a-zA-Z0-9.+:*]*(?:-[a-zA-Z0-9.+:*]+)*(?:_\d+(?:,\d+)?|,\d+(?:_\d+|,\d+)?)?\z/
    STAGES = %w[pl snap alpha beta pre rc].freeze
    ZERO = [0, 0, 0].freeze
    STAR = [-2, 0, 0].freeze
    MAX_COMPONENT = (1 << 63) - 1
    MAX_SUFFIX = (1 << 64) - 1

    def valid?(value)
      PATTERN.match?(value.to_s.strip)
    end

    def prerelease?(value)
      split(value)[1].match?(/(?<![a-z])(?:snap|alpha|beta|pre|rc)(?![a-z])/i)
    end

    def compare(left, right)
      epoch_a, version_a, revision_a = split(left)
      epoch_b, version_b, revision_b = split(right)
      return epoch_a <=> epoch_b unless epoch_a == epoch_b

      order = compare_components(StringScanner.new(version_a), StringScanner.new(version_b))
      order.zero? ? revision_a <=> revision_b : order
    end

    def split(value)
      version = value.to_s.strip.rpartition("-").last
      base, separator, suffix = version.rpartition("_")
      if separator.empty?
        base, separator, epoch = version.rpartition(",")
        return [0, version, 0] if separator.empty?
        return [number(epoch, MAX_SUFFIX), base, 0]
      end

      revision, _, epoch = suffix.partition(",")
      [number(epoch, MAX_SUFFIX), base, number(revision, MAX_SUFFIX)]
    end

    # pkg saturates overflowing numeric fields at the native integer limit.
    def number(digits, limit = MAX_COMPONENT)
      [digits[/[1-9]\d{0,20}/].to_i, limit].min
    end

    def compare_components(left, right)
      until left.eos? && right.eos?
        # Pad each block with zeroes up to the next plus sign.
        if (left.eos? || left.peek(1) == "+") && (right.eos? || right.peek(1) == "+")
          left.skip(/\+/)
          right.skip(/\+/)
          next
        end

        order = component(left) <=> component(right)
        return order unless order.zero?
      end
      0
    end

    def component(scanner)
      return ZERO if scanner.eos? || scanner.peek(1) == "+"
      return STAR if scanner.skip(/\*[^+]*/)

      digits = scanner.scan(/\d+/)
      major = digits ? number(digits) : -1
      letter = patch = 0
      if (word = scanner.check(/[a-zA-Z]+/)&.downcase)
        # 10alpha compares as 10.alpha, but 10a is a single component.
        return [major, 0, 0] if digits && STAGES.include?(word)

        scanner.pos += word.bytesize
        letter = word.ord unless word == "pl"
        level = scanner.scan(/\d+/)
        patch = level ? number(level) : -1
      end
      scanner.skip(/[^a-zA-Z0-9+*]+/)
      [major, letter, patch]
    end
  end
end
