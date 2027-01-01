# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Gem comma-separated requirements, such as `~> 1.2, >= 1.2.5` and `>= 3, < 2`, are split and intersected instead of being treated as one version or a union.
- Serializing an empty gem range now raises `ArgumentError` instead of producing `vers:gem/`, which parses as unbounded.
- A gem comma list whose `~>` expansion would serialize to more than 64 constraints is rejected, so the vers URI can be parsed again.
- Four-segment gem `~>` upper bounds follow Gem::Requirement bump semantics, so `~> 1.2.3.4` is `< 1.2.4`.
- An exact gem version removed by `!=` is an empty range.
- A gem comma list whose serialized form exceeds the length limit is rejected.

## [2.1.0] - 2026-12-20

### Added

- An `opam` scheme that orders versions the way opam does: the Debian algorithm without an epoch, where a version may start with a letter and `~` sorts before the end of the version.
- `Vers.satisfies?` and `VersionRange#contains?` accept `include_prerelease: true`, which matches prereleases against npm and Cargo ranges whose bounds carry no prerelease tag.

### Fixed

- npm and Cargo ranges reject operators without a version instead of matching every version.
- npm and Cargo ranges whose comparators have an empty intersection, such as `>2.0.0 <1.0.0`, raise `ArgumentError` instead of serializing as a satisfiable range.
- Cargo native ranges accept `,` as the AND separator and read a bare version such as `1.2.3` as a caret requirement, as Cargo does.
- Concurrent constraint cache eviction no longer causes valid range checks to raise `NoMethodError`.
- Debian comparison no longer hangs on a version containing a NUL byte, and Debian validation rejects one.
- Go comparison compares a `v`-prefixed version with an unprefixed one by their numbers, so `v1.5.0` is inside `>= 1.0.0, < 2.0.0`.

## [2.0.0] - 2026-08-28

### Added

- Bazel module version comparison, validation, normalization, cleaning, stable classification, and prerelease classification.
- Scheme-aware comparison, validation, normalization, cleaning, stable classification, and prerelease classification across language registries, distribution packages, SemVer variants, and other version formats.
- Native range parsing for Composer, Pub, Conan, OpenSSL, and nginx, with expanded behavior for existing npm, Cargo, RubyGems, PyPI, Maven, and NuGet parsers.
- Data-driven comparison, containment, native conversion, validation, and canonical parsing tests from `vers-spec`, upstream package managers, and the Go implementation.

### Changed

- Version ranges retain their canonical scheme through containment and set operations, and reject algebra between incompatible schemes.
- VERS serialization canonicalizes scheme aliases and rejects a scheme that conflicts with the range.
- Canonical VERS parsing rejects uppercase types, whitespace, malformed pipes, invalid percent encoding, unencoded reserved characters, duplicate versions, and unsorted constraints when strict parsing is requested.
- Typed wildcard ranges reject invalid candidate versions.
- APK comparison and validation now follow apk-tools tokens instead of Gentoo version rules.
- The minimum supported Ruby version is now 3.3.

### Fixed

- Unioning an unbounded interval with a bounded interval now remains unbounded.
- Range unions retain exclusions when the other operand does not contain the excluded version.
- VERS serialization no longer adds an empty constraint to unbounded ranges with exclusions.
- SemVer comparison handles surrounding whitespace consistently with validation.
- npm partial and prerelease ranges retain their membership after VERS serialization.
- Cargo and PyPI intersections follow their scheme-specific build and local version equality rules.

## [1.1.0] - 2026-02-24

### Added
- Scheme-specific version comparison for Maven and NuGet via `Version.compare_with_scheme` and `Vers.compare_with_scheme`
- `Vers::MavenVersion` module with Maven qualifier ordering (alpha < beta < milestone < rc < snapshot < release < sp), digit/letter transitions, sublist rules, qualifier aliases, and trailing zero normalization
- `Vers::NuGetVersion` module with 4-part numeric versions, case-insensitive prereleases, and build metadata stripping
- `scheme` parameter threaded through `Interval`, `VersionRange`, `Constraint`, and `Parser` so Maven and NuGet ranges use their own comparison rules in `contains?`, `intersect`, and other interval operations
- 1010 conformance test cases from the vers-spec test suite for Maven and NuGet version comparison

## [1.0.3] - 2026-01-09

### Added
- Added LICENSE file with MIT license text
- Added license field to gemspec

## [1.0.2] - 2025-08-20

### Fixed
- Fixed whitespace handling in version constraint parsing

## [1.0.1] - 2025-01-25

### Added
- **Comprehensive Benchmark Suite**: Added `rake benchmark` tasks for performance analysis
  - `rake benchmark:parse` - Parsing performance across native and VERS URI formats
  - `rake benchmark:schemes` - Performance comparison across package manager schemes
  - `rake benchmark:memory` - Memory usage and object allocation analysis
  - `rake benchmark:stress` - Complexity stress tests with various input patterns
  - `rake benchmark:all` - Run all benchmarks

### Performance
- **60-75% Performance Improvements** across core operations with zero API changes
- **Version Parsing**: Added caching for Version objects (78K ranges/sec vs 48K previously)
- **Version Comparison**: Optimized comparison logic (1.2M comparisons/sec vs 507K previously)  
- **Constraint Parsing**: Added caching with pre-compiled regex patterns
- **Range Parsing**: Optimized NPM range parsing with pattern caching
- **Containment Checks**: Improved efficiency (257K checks/sec vs 67K previously)

### Internal
- Added LRU-style caching for parsed Version and Constraint objects
- Pre-compiled regex patterns for common NPM range formats
- Optimized version parsing algorithm for dot-separated patterns
- Enhanced parser with range result caching

## [1.0.0] - 2025-01-25

### Added
- **JSON Test Dataset** (`test-suite-data.json`) with 37 comprehensive test cases for cross-language compatibility
- **Enhanced NPM Support**: X-ranges (`1.2.x`), OR logic (`||`), wildcard support, invalid range validation
- **Maven Union Ranges**: Complex multi-range support like `"[2.0,2.3.1] , [2.4.0,2.12.2) , [2.13.0,2.15.0)"`
- **Prerelease Version Handling**: Caret and hyphen ranges with prerelease versions
- **Specification Compliance Tests**: Automated test suite validating VERS spec compliance
- **Cross-Ecosystem Compatibility Tests**: Verify equivalent ranges work across package managers
- **Bidirectional Conversion Tests**: Ensure parsing and regenerating produces equivalent results
- **Enhanced Rake Tasks**: 
  - `rake spec:compliance` - Run VERS specification compliance test suite
  - `rake spec:test_data` - Show JSON test dataset information
- **Comprehensive Error Handling**: Invalid ranges like `"blerg"` and `"git+https://..."` raise proper errors
- **Maven Malformed Range Validation**: Detect and reject invalid bracket notation like `"(1.0.0]"`

### Enhanced
- **NPM Parser**: Added support for empty ranges, X-ranges, OR logic, and invalid range detection
- **Maven Parser**: Fixed union range parsing with proper bracket preservation
- **Test Coverage**: Expanded from 113 to 129 tests with 725 assertions, all passing
- **Documentation**: Added package manager syntax comparison table inspired by Eve Martin-Jones and Elitsa Bankova's presentation

## [0.1.0] - 2025-01-25

### Added

- **Initial release** of Vers Ruby gem for parsing, comparing and sorting versions according to the VERS specification
- **Mathematical interval model** for precise version range representation
- **Universal version range parsing** with support for 6 package ecosystems:
  - npm (Node.js): Caret ranges (^1.2.3), tilde ranges (~1.2.3), hyphen ranges (1.2.3 - 2.3.4)
  - gem (RubyGems): Pessimistic operator (~> 1.2), standard operators (>=, <=, etc.)
  - pypi (Python): Comma-separated constraints (>=1.0,<2.0), exclusions (!=1.5.0)
  - maven (Java): Bracket notation ([1.0,2.0], (1.0,2.0), [1.0,2.0))
  - debian: Standard comparison operators (>=1.0.0, <<2.0.0)
  - rpm: Standard comparison operators (>=1.0.0, <=2.0.0)
- **VERS URI format support** - parse and generate vers URI strings (e.g., `vers:npm/>=1.2.3|<2.0.0`)
- **Bidirectional conversion** between native package manager syntax and universal vers URI format
- **Set operations** on version ranges:
  - Union: combine multiple version ranges
  - Intersection: find overlapping versions
  - Complement: find versions NOT in a range
  - Exclusion: remove specific versions from ranges
- **Semantic versioning features** inspired by the semantic gem:
  - Version increment methods (`increment_major`, `increment_minor`, `increment_patch`)
  - Pessimistic constraint checking (`version.satisfies?("~> 1.2")`)
  - Prerelease and build metadata support
  - Version comparison and normalization
- **Comprehensive error handling** with detailed parsing exceptions
- **Core classes**:
  - `Vers::Version` - semantic version parsing and comparison
  - `Vers::Interval` - mathematical interval representation with bounds
  - `Vers::VersionRange` - collection of intervals with set operations
  - `Vers::Constraint` - individual version constraints (>=, <, etc.)
  - `Vers::Parser` - extensible translation layer for package manager syntaxes
- **Complete test coverage** with 113 tests and 366 assertions
- **Comprehensive RDoc documentation** for all public APIs
- **Development tooling**:
  - Rake tasks for specification validation and examples
  - Security policy and contributing guidelines
  - GitHub Actions-ready project structure

### Documentation

- **README.md** with comprehensive usage examples and API documentation
- **CONTRIBUTING.md** with development guidelines and project structure
- **SECURITY.md** with vulnerability reporting procedures
- **VERSION-RANGE-SPEC.rst** - official VERS specification included in repository
- **RDoc documentation** for all classes and methods

### Dependencies

- **Ruby 3.2+** required
- **No runtime dependencies** - pure Ruby implementation
- **Minitest** for testing (development dependency only)

[Unreleased]: https://github.com/andrew/vers/compare/v2.1.0...HEAD
[2.1.0]: https://github.com/andrew/vers/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/andrew/vers/compare/v1.3.1...v2.0.0
[1.1.0]: https://github.com/andrew/vers/compare/v1.0.3...v1.1.0
[1.0.3]: https://github.com/andrew/vers/compare/v1.0.2...v1.0.3
[1.0.2]: https://github.com/andrew/vers/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/andrew/vers/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/andrew/vers/compare/v0.1.0...v1.0.0
[0.1.0]: https://github.com/andrew/vers/releases/tag/v0.1.0
